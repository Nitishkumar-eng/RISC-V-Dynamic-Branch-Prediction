"""Assemble once, run both RTL variants and compare each commit to Unicorn."""
import random
import subprocess
import struct
from pathlib import Path
from unicorn import Uc, UC_ARCH_RISCV, UC_MODE_RISCV32, UC_HOOK_MEM_WRITE, UC_HOOK_MEM_READ, UC_MEM_WRITE
from unicorn.riscv_const import UC_RISCV_REG_X0, UC_RISCV_REG_PC

BUILD = Path('build')
PREFIX = 'riscv64-unknown-elf-'
STOP = 0x00100073


def generate(seed):
    rng = random.Random(seed)
    reg = lambda: 'x%d' % rng.randrange(16)
    lines = ['lui x31,0x10']
    for i in range(1, 16):
        lines.append(f'li x{i},{rng.randrange(-2**31, 2**31)}')
    for i in range(500):
        d, a, b = reg(), reg(), reg()
        group = rng.randrange(6)
        if group == 0:
            op = rng.choice('add sub xor or and sll srl sra slt sltu'.split())
            lines.append(f'{op} {d},{a},{b}')
        elif group == 1:
            op = rng.choice('addi xori ori andi slti sltiu'.split())
            lines.append(f'{op} {d},{a},{rng.randrange(-2048,2048)}')
        elif group == 2:
            op = rng.choice(['slli', 'srli', 'srai'])
            lines.append(f'{op} {d},{a},{rng.randrange(32)}')
        elif group == 3:
            op = rng.choice('beq bne blt bge bltu bgeu'.split())
            lines.extend([f'{op} {a},{b},1f', f'addi {d},{a},1', '1: nop'])
        else:
            op = rng.choice('lb lbu lh lhu lw sb sh sw'.split())
            width = {'b': 1, 'h': 2, 'w': 4}[op[1]]
            lines.append(f'{op} {d},{rng.randrange(0,128,width)}(x31)')
    return '\n'.join(lines + ['ebreak', ''])


def assemble(source):
    base = BUILD / source.stem
    obj, elf, binary = [base.with_suffix(ext) for ext in ['.o', '.elf', '.bin']]
    subprocess.run([PREFIX+'as', '-march=rv32i', '-mabi=ilp32', source, '-o', obj], check=True)
    subprocess.run([PREFIX+'ld', '-m', 'elf32lriscv', '-Ttext=0', '--no-relax',
                    '-e', '0', obj, '-o', elf], check=True)
    subprocess.run([PREFIX+'objcopy', '-O', 'binary', '-j', '.text', elf, binary], check=True)
    code = binary.read_bytes()
    assert 0 < len(code) <= 16384 and len(code) % 4 == 0
    base.with_suffix('.hex').write_text(''.join(f'{word:08x}\n' for word, in struct.iter_unpack('<I', code)))
    return code


def verify(source, code, mode, stop):
    name = source.stem
    trace = BUILD / f'{name}-{mode}.trace'
    cmd = ['vvp', BUILD/mode, f'+image=build/{name}.hex',
           f'+words={len(code)//4}', f'+trace={trace}']
    if name in ('loop', 'hazards'):
        cmd.append(f'+wave=build/{name}-{mode}.vcd')
    subprocess.run(cmd, check=True)
    cpu = Uc(UC_ARCH_RISCV, UC_MODE_RISCV32)
    cpu.mem_map(0, 0x4000)
    cpu.mem_map(0x10000, 4096)
    cpu.mem_write(0, code)
    cpu.reg_write(UC_RISCV_REG_PC,0)
    events = []

    def memory(uc, access, address, size, value, user):
        write = access == UC_MEM_WRITE
        lane = address % 4
        mask = ((1 << size)-1) << lane if write else 0
        data = (value % (1 << (8*size))) << (8*lane) if write else 0
        assert address == effective, (context,address,effective)
        events.append((int(not write), mask, address-lane, data))

    cpu.hook_add(UC_HOOK_MEM_WRITE | UC_HOOK_MEM_READ, memory)
    count = branches = misses = redirects = 0
    table = [1]*64
    global_table = [1]*256
    chooser = [1]*64
    history = 0
    updates = []
    def step(c, up):
        return max(0,min(3,c+(1 if up else -1)))
    for line in trace.read_text().splitlines():
        ref_pc = cpu.reg_read(UC_RISCV_REG_PC)
        ref_ir = int.from_bytes(cpu.mem_read(ref_pc, 4), 'little')
        context = f'{name} {mode} commit {count} PC {ref_pc:#x} {line}'
        if line.startswith('STOP'):
            cycles, pc, ir = [int(x, 16) for x in line.split()[1:]]
            assert (pc, ir) == (ref_pc, ref_ir) and ir == stop, context
            assert cycles == count + 3 + 2*redirects, context
            if name == 'loop':
                assert int.from_bytes(cpu.mem_read(0x10000,4),'little') == 5050
                assert misses == (99 if mode=='static' else 2)
            if name=='crc32':
                import zlib
                assert int.from_bytes(cpu.mem_read(0x10000,4),'little')==zlib.crc32(bytes(range(256))*2)
            if name=='sort':
                x,values=7,[]
                for _ in range(64):
                    x=(x*33+13)&0xffffffff
                    values.append(x)
                assert list(struct.unpack('<64I',cpu.mem_read(0x10000,256)))==sorted(values)
            if name=='filter':
                samples=[(11+i*37+128)%256-128 for i in range(512)]
                expected=bytes((sum(samples[i:i+8])//8)&255 for i in range(505))
                assert cpu.mem_read(0x10400,len(expected))==expected
            return count, branches, misses, cycles
        cycle,pc,ir,npc,rd,val,load,mask,addr,data,branch,miss,redirect,effective = (
            int(x,16) for x in line.split())
        assert (pc,ir) == (ref_pc,ref_ir), context
        events.clear()
        cpu.emu_start(pc, 0x4000, count=1)
        actual = cpu.reg_read(UC_RISCV_REG_PC)
        opcode = ir & 127
        target = 0 if opcode in (0x63,0x23,0x0f) else (ir>>7)&31
        expect = cpu.reg_read(UC_RISCV_REG_X0+target)
        assert (npc,rd,val)==(actual,target,expect), (context,actual,target,expect)
        valid = sum(255 << (8*i) for i in range(4) if mask & (1<<i))
        observed = [(load,mask,addr,data & valid)] if load or mask else []
        assert observed == events, (context,events)
        assert branch == (opcode == 0x63), context
        # The fetch edge is two cycles earlier. A simultaneous table write
        # becomes visible only on the following fetch.
        while updates and updates[0][0] < cycle-2:
            _, idx, key, local, glob, outcome = updates.pop(0)
            table[idx] = step(table[idx],outcome)
            global_table[key] = step(global_table[key],outcome)
            history = ((history<<1) | outcome) & 255
            if local != glob:
                chooser[idx] = step(chooser[idx],glob==outcome)
        if branch:
            idx = (pc>>2)&63
            key = ((pc>>2)&255)^history
            local, glob = table[idx]>=2, global_table[key]>=2
            predicted = mode!='static' and (glob if mode=='hybrid' and chooser[idx]>=2 else local)
            taken = actual != pc+4  # test programs avoid branch offsets of +4
            assert miss == (predicted != taken), context
            updates.append((cycle,idx,key,local,glob,taken))
        assert redirect == (miss or (opcode==0x67 and actual!=pc+4)), context
        count += 1
        branches += branch
        misses += miss
        redirects += redirect
    raise AssertionError('missing stop event')


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("Checks require Python without -O")
    sources = sorted(Path('programs').glob('*.S'))
    stops = {}
    for seed in range(8):
        path = BUILD/f'random{seed}.S'
        path.write_text(generate(seed))
        sources.append(path)
    for name, word in [('illegal',0xffffffff), ('badload',0x00202083),
                       ('badstore',0x00102123), ('badjump',0x002000ef), ('ecall',0x73)]:
        path = BUILD/f'{name}.S'
        path.write_text(f'addi x1,x0,7\n.word {word:#x}\n')
        stops[name] = word
        sources.append(path)
    rows = ['| Program | Retired | Branches | Hybrid misses | Bimodal misses | Static misses | Hybrid cycles | Bimodal cycles | Static cycles |',
            '|---|' + '---:|'*8]
    totals = [0]*8
    for source in sources:
        code = assemble(source)
        hyb, dyn, sta = [verify(source,code,m,stops.get(source.stem,STOP)) for m in ('hybrid','dynamic','static')]
        assert hyb[:2] == dyn[:2] == sta[:2]
        values = [*dyn[:2],hyb[2],dyn[2],sta[2],hyb[3],dyn[3],sta[3]]
        totals = [a+b for a,b in zip(totals,values)]
        rows.append('| '+source.stem+' | '+' | '.join(map(str,values))+' |')
    rows.append('| **Total** | '+' | '.join(map(str,totals))+' |')
    report = '\n'.join(rows)+'\n'
    print(report)
    (BUILD/'results.md').write_text(report)
