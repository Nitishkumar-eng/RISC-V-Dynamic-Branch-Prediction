"""Convert settled VCD values into cycle diagrams for the two trace windows."""
from pathlib import Path


def samples(name):
    ids, values = {}, {}
    t = 0
    for line in Path(f'build/{name}-dynamic.vcd').read_text().splitlines():
        if line.startswith('$var'):
            _, _, _, key, signal, *_ = line.split()
            ids.setdefault(key, signal)
        elif line.startswith('#'):
            t = int(line[1:])
        elif line and line[0] in '01xbz':
            v, key = line[1:].split() if line[0]=='b' else (line[0],line[1:])
            signal = ids[key]
            if signal == 'clk' and v == '1' and t >= 35000:
                yield values.copy()
            values[signal] = v


def diagram(name, title, start, signals, labels):
    rows = signals.split()
    cycles = list(samples(name))[start-1:start+11]
    assert len(cycles)==12
    height = 126+len(rows)*38
    out = [f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1140 {height}" width="1140" height="{height}">',
           '<rect width="100%" height="100%" fill="#101c30"/>',
           '<g fill="#e5efff" font-family="monospace" font-size="17">',
           f'<text x="22" y="35" font-size="23" font-weight="bold">{title}</text>',
           '<text x="22" y="96">Cycle</text>']
    for l,r,label,color in labels:
        x=157+(l-start)*80
        w=(r-l+1)*80
        out.append(f'<rect x="{x}" y="48" width="{w}" height="{height-60}" fill="{color}" opacity=".16"/>')
        out.append(f'<text x="{x+w/2}" y="68" fill="{color}" text-anchor="middle">{label}</text>')
    for i,c in enumerate(cycles):
        x=157+80*i
        out.append(f'<path d="M{x} 78V{height-14}" stroke="#42516c"/>')
        out.append(f'<text x="{x+40}" y="96" text-anchor="middle">{i+start}</text>')
    for j,key in enumerate(rows):
        y=133+j*38
        out.append(f'<text x="22" y="{y-3}">{key.upper()}</text>')
        path=''
        for i,c in enumerate(cycles):
            x=157+80*i
            if key in ('pc','xpc','wmask','dest'):
                v=format(int(c[key],2),'02X')
                if key=='xpc' and c['xv']=='0':
                    v='–'
                out.append(f'<text x="{x+40}" y="{y-3}" fill="#a5caff" text-anchor="middle">{v}</text>')
            else:
                h=y-19*int(c[key])
                path+=(f'M{x} {h}' if i==0 else f'V{h}')+f'H{x+80}'
        if path:
            out.append(f'<path d="{path}" stroke="#67e8c5" stroke-width="2.5" fill="none"/>')
    Path('build',name+'.svg').write_text('\n'.join(out+['</g></svg>'])+'\n')


blue, gold, green = '#95c6ff','#ffc48a','#70efd0'
diagram('loop','Loop branch   /   from cold miss to correct prediction',4,
        'pc xpc branch xguess taken miss redirect retire',
        [(7,7,'Miss',gold),(8,9,'Flush',blue),(12,12,'Hit',green),(15,15,'Hit',green)])
diagram('hazards','Memory and control flow   /   speculative stores suppressed',11,
        'pc xpc load wmask dest redirect retire fault',
        [(13,13,'SB',green),(14,14,'BEQ',gold),(15,16,'Flush',blue),
         (17,17,'JAL',green),(20,20,'JALR',gold),(21,22,'Flush',blue)])
