"""Use the frozen model so regressions need no training dependencies."""
from pathlib import Path
import json, struct, subprocess
data=json.loads(Path('edge/trained/iris.json').read_text())
def pack(xs):
    assert len(xs)==4 and all(-128<=n<=127 for n in xs)
    return sum((v&255)<<(i*8) for i,v in enumerate(xs))

def layer(x,params,hidden):
    y=[]
    for j,bias in enumerate(params['bias']):
        n=bias+sum(a*w[j] for a,w in zip(x,params['columns']))
        s=params['shift']
        q=(abs(n)+(1<<(s-1)))>>s
        y.append(max(0 if hidden else -128,min(127,-q if n<0 else q)))
    return y

def save(name,words):
    Path('build/'+name+'.hex').write_text(''.join(f'{w & 0xffffffff:08x}\n' for w in words))

lines=[]
words=[]
first,second=data['layers']
for p in data['layers']:
    words += [pack(c) for c in p['columns']]+p['bias']+[p['shift']]
for i,w in enumerate(words):
    lines.extend([f'li t0,0x{w&0xffffffff:08x}',f'sw t0,{4*i}(a0)'])
lines.append('jal ra,configure')
scores=[]
correct=0
for x,y in zip(data['features'],data['labels']):
    value=layer(layer(x,first,True),second,False)
    correct+=max(range(3),key=value.__getitem__)==y
    scores.append(pack(value))
    lines.extend([f'li a5,0x{pack(x):08x}','jal ra,infer'])
assert len(scores)==30 and len(words)==18
print('Held out 30, float correct',sum(a==b for a,b in zip(data['float_predictions'],data['labels'])),'INT8 correct',correct)
save('iris_scores',scores)
save('iris_labels',data['labels'])
Path('build/stimulus.inc').write_text('\n'.join(lines)+'\n')
for tool,args in [('as','-march=rv32i -mabi=ilp32 edge/firmware.S -o build/iris.o'),
                  ('ld','-m elf32lriscv -Ttext=0 --no-relax -e 0 build/iris.o -o build/iris.elf'),
                  ('objcopy','-O binary -j .text build/iris.elf build/iris.bin')]:
    subprocess.run(['riscv64-unknown-elf-'+tool]+args.split(),check=True)
rom=[v for v, in struct.iter_unpack('<I',Path('build/iris.bin').read_bytes())]
assert len(rom)<=1024
save('iris',rom+[0]*(1024-len(rom)))
