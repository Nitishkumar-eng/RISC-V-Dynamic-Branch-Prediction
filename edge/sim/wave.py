"""Render scalar VCD levels between consecutive rising edges."""
from pathlib import Path

signals = 'start busy cfg_valid done loaded launch processing out_valid valid write_apb read_apb ready'.split()
ids,values,samples = {},{},[]
for line in Path('build/edge.vcd').read_text().splitlines():
    if line.startswith('$var'):
        _,_,_,key,name,*_ = line.split()
        ids.setdefault(key,name)
    elif line.startswith('#'):
        time=int(line[1:])
    elif line and line[0] in '01xz':
        name=ids[line[1:]]
        if name=='clk' and line[0]=='1' and time>=35000:
            samples.append(values.copy())
        values[name]=line[0]
start=next(i for i,v in enumerate(samples) if v['start']=='1')-4
end=start+110
assert any(v['out_valid']=='1' for v in samples[start:end])
s=['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1200 530" width="1200" height="530">',
   '<rect width="100%" height="100%" fill="#101c30"/>',
   '<g font-family="monospace" font-size="16" fill="#dceafe">',
   '<text x="20" y="36" font-size="22">Model upload, first inference and APB readback</text>',
   '<text x="20" y="70">Cycle</text>']
for i in range(0,111,10):
    x=176+i*9
    s.append(f'<path stroke="#344968" d="M{x} 78V515"/><text x="{x}" y="70" text-anchor="middle">{i+start+1}</text>')
for j,name in enumerate(signals):
    y=110+j*36
    color=['#95c6ff','#6eebcd','#ffc786'][0 if j<5 else 1 if j<9 else 2]
    s.append(f'<text x="20" y="{y-4}">{name.upper()}</text>')
    path=''
    for i,v in enumerate(samples[start:end]):
        level=y-20*int(v[name])
        if i==0:
            path=f'M176 {level}'
        elif v[name]!=samples[start+i-1][name]:
            path+=f'H{176+9*i}V{level}'
    s.append(f'<path d="{path}H1166" stroke="{color}" fill="none" stroke-width="2.3"/>')
Path('build/edge.svg').write_text('\n'.join(s+['</g></svg>'])+'\n')
