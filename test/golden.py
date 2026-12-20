#!/usr/bin/env python3
# Golden model Python untuk shared8051 (21-byte program, 5 workload).
# Diambil verbatim dari GOLDEN_PY di CELL_GDS02_v2.py, ditambah definisi
# write() lokal supaya file ini bisa dijalankan sendiri:
#     python3 golden.py
# Menghasilkan file .mem di direktori ini (test/), yang dibaca tb.v:
# initial_ram.mem, program.mem, expected_meta.mem, expected_ram.mem,
# expected_cycles.mem, lengths.mem
# Harapan: 220 retirement / 1180 active clocks.
from pathlib import Path


def write(name, content):
    """Tulis file .mem di samping script ini (direktori test/)."""
    Path(__file__).with_name(name).write_text(content)


from copy import deepcopy
# Program versi selaras, 21 byte (9 byte init + 12 byte loop), loop_start = 9.
# Sama seperti assemble_program() di sel 36 (CELL5_1); ditulis ulang di sini
# supaya sel golden ini bisa dibaca/dijalankan sendiri.
def assemble_program(x_base, w_base, vec_len, sum_addr=0x30):
    return bytes([0x78, x_base, 0x79, w_base, 0x7A, vec_len, 0x75, sum_addr, 0x00,
                  0xE6, 0x87, 0xF0, 0xA4, 0x25, 0x30, 0xF5, 0x30, 0x08, 0x09, 0xDA, 0xF4])

def initial(x,w):
    # Host HANYA memuat X/W. R0/R1/R2/RAM[30H] mulai 0, lalu diset program init.
    assert len(x)==len(w) and 1<=len(x)<=16 and all(0<=v<=255 for v in x+w)
    r=[0]*128;r[0x40:0x40+len(x)]=x;r[0x50:0x50+len(w)]=w
    return {'PC':0,'A':0,'B':0,'PSW':0,'RAM':r}
def update_flag(s,bit,v):s['PSW']=(s['PSW']&~(1<<bit))|(bool(v)<<bit)
def signed8(v):return v if v<128 else v-256
DUR={0x78:4,0x79:4,0x7A:4,0x75:5,0xE6:4,0x87:5,0xA4:12,0x25:5,0xF5:4,0x08:4,0x09:4,0xDA:5}
NAME={0x78:'MOV R0,#imm',0x79:'MOV R1,#imm',0x7A:'MOV R2,#imm',0x75:'MOV 30H,#imm',
      0xE6:'MOV A,@R0',0x87:'MOV B,@R1',0xA4:'MUL AB',0x25:'ADD A,30H',0xF5:'MOV 30H,A',
      0x08:'INC R0',0x09:'INC R1',0xDA:'DJNZ R2,rel'}

def isa_step(s, prog):
    p=s['PC'];op=prog[p];r=s['RAM']
    if op in (0x78,0x79,0x7A):
        s['PC']+=2; r[op-0x78]=prog[p+1]
    elif op==0x75:
        assert prog[p+1]==0x30; s['PC']+=3; r[prog[p+1]]=prog[p+2]
    elif op==0xE6:
        s['PC']+=1; s['A']=r[r[0]]
    elif op==0x87:
        assert prog[p+1]==0xF0; s['PC']+=2; s['B']=r[r[1]]
    elif op==0xA4:
        s['PC']+=1; prod=s['A']*s['B']; s['A']=prod%256; s['B']=prod//256
        update_flag(s,7,0); update_flag(s,2,prod>255)
    elif op==0x25:
        assert prog[p+1]==48; s['PC']+=2; a,b=s['A'],r[48]; s['A']=(a+b)%256
        update_flag(s,7,a+b>255); update_flag(s,6,a%16+b%16>15)
        update_flag(s,2,not -128<=signed8(a)+signed8(b)<=127)
    elif op==0xF5:
        assert prog[p+1]==48; s['PC']+=2; r[48]=s['A']
    elif op in (0x08,0x09):
        s['PC']+=1; r[op-8]=(r[op-8]+1)%256
    elif op==0xDA:
        s['PC']+=2; r[2]=(r[2]-1)%256
        if r[2]!=0: s['PC']=(s['PC']+signed8(prog[p+1]))%65536
    else: raise ValueError('not in subset')
    # P mengikuti A setelah SETIAP instruksi (RTL: P = ^A, kombinasional).
    update_flag(s,0,bin(s['A']).count('1')%2)
    return NAME[op]

workloads=[([2,3,4],[5,6,7]),([200,255],[3,2]),([0],[255]),
           ([127,1,255],[1,1,255]),(list(range(16)),list(range(16)))]
initial_bytes=[];prog_bytes=[];meta=[];ram_expected=[];cycles=[];lengths=[]
for xx,ww in workloads:
    s=initial(xx,ww);initial_bytes.extend(s['RAM']);lengths.append(len(xx))
    prog=assemble_program(0x40,0x50,len(xx));assert len(prog)==21;prog_bytes.extend(prog)
    nclk=0
    while s['PC']<len(prog):
        op=prog[s['PC']];isa_step(s,prog)
        duration=DUR[op]
        if op==0xDA and s['RAM'][2]!=0:duration=6
        cycles.append(duration);nclk+=duration
        meta.append((s['PC']<<24)|(s['A']<<16)|(s['B']<<8)|s['PSW'])
        ram_expected.extend(s['RAM'])
    exact=sum(x*w for x,w in zip(xx,ww))
    assert s['RAM'][48]==exact%256 and s['PC']==21
    print('REFERENCE N=',len(xx),'exact=',exact,'sum8=',s['RAM'][48],'clocks=',nclk)
assert len(meta)==220 and sum(cycles)==1180 and len(ram_expected)==220*128
def memfile(name,values,width):
    write(name,''.join(f'{v:0{width}x}\n' for v in values))
memfile('initial_ram.mem',initial_bytes,2)
memfile('program.mem',prog_bytes,2)
memfile('expected_meta.mem',meta,10)
memfile('expected_ram.mem',ram_expected,2)
memfile('expected_cycles.mem',cycles,2)
memfile('lengths.mem',lengths,2)
print('Golden trace Python siap: 220 retirement / 1180 active clocks.')
