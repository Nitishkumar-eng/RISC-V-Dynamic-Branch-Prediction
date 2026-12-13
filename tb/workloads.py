"""Run separate application benchmarks without changing the original 17 cases."""
from pathlib import Path
from check import assemble,verify,STOP,BUILD

rows=['| Workload | Retired | Branches | Hybrid misses | Bimodal misses | Static misses | Hybrid cycles | Bimodal cycles | Static cycles |',
      '|---|'+'---:|'*8]
totals=[0]*8
for src in sorted(Path('workloads').glob('*.S')):
    code=assemble(src)
    h,b,s=[verify(src,code,m,STOP) for m in ('hybrid','dynamic','static')]
    assert h[:2]==b[:2]==s[:2]
    values=[*h[:2],h[2],b[2],s[2],h[3],b[3],s[3]]
    totals=[x+y for x,y in zip(totals,values)]
    rows.append('| '+src.stem+' | '+' | '.join(map(str,values))+' |')
assert len(rows)==5
rows.append('| **Total** | '+' | '.join(map(str,totals))+' |')
report='\n'.join(rows)+'\n'
print(report)
(BUILD/'workloads.md').write_text(report)
