import pathlib as p, subprocess as s, shutil, hashlib, struct
from elftools.elf.elffile import ELFFile
from elftools.elf.sections import SymbolTableSection
old,new=p.Path('old'),p.Path('new')
work=p.Path('stripped'); work.mkdir()
def files(root):
    return {f.relative_to(root):f for f in root.rglob('*') if f.is_file() and not f.is_symlink() and f.name not in ('.PKGINFO','.MTREE','.BUILDINFO','.INSTALL')}
a,b=files(old),files(new)
def digest(f):
    return hashlib.sha256(f.read_bytes()).hexdigest()
def elf(f):
    with f.open('rb') as h: return h.read(4)==b'\x7fELF'
def inspect(f):
    with f.open('rb') as h:
        e=ELFFile(h)
        # Strip-debug can legitimately update ELF section-table metadata in the
        # first PT_LOAD segment (not executed). Mask only those header fields.
        def norm(seg):
            data=bytearray(seg.data())
            if seg['p_offset']==0:
                assert e.elfclass==64
                for start,length in ((40,8),(58,6)): data[start:start+length]=bytes(length)
            return bytes(data)
        loads=[(dict(seg.header),hashlib.sha256(norm(seg)).hexdigest()) for seg in e.iter_segments() if seg['p_type']=='PT_LOAD']
        alloc={sec.name:(sec['sh_type'],sec['sh_flags'],sec['sh_addr'],sec['sh_size'],hashlib.sha256(sec.data()).hexdigest() if sec['sh_type']!='SHT_NOBITS' else None) for sec in e.iter_sections() if sec['sh_flags']&2}
        debug={sec.name:sec['sh_size'] for sec in e.iter_sections() if sec.name.startswith(('.debug_','.zdebug_','.gnu.debuglto_'))}
        assert all(not e.get_section_by_name(n)['sh_flags']&2 for n in debug)
        dynamic=e.get_section_by_name('.dynsym')
        imports=[(sym.name,dict(sym.entry)) for sym in dynamic.iter_symbols() if sym['st_shndx']=='SHN_UNDEF'] if dynamic is not None else []
        return (loads,alloc,imports,debug)
gain=0; failed=False
for name in sorted(set(a)|set(b),key=lambda n:(b[n].stat().st_size if n in b else 0)-(a[n].stat().st_size if n in a else 0),reverse=True):
    o=a.get(name); n=b.get(name)
    os=o.stat().st_size if o else 0; ns=n.stat().st_size if n else 0
    if n and o and digest(o)==digest(n):
        continue
    print(f'DIFF {name} old={os} new={ns} delta={ns-os}',flush=True)
    if n and elf(n):
        before=inspect(n)
        if o and elf(o): print('OLD_DWARF',name,sum(inspect(o)[3].values()),flush=True)
        if not before[3]: continue
        out=work/name;out.parent.mkdir(parents=True,exist_ok=True)
        shutil.copy2(n,out);s.run(['strip','--strip-debug',str(out)],check=True)
        after=inspect(out)
        if before[:3]!=after[:3]:
            print('SEGMENTS_OLD_NEW',before[0],after[0],flush=True)
            print('ALLOC_DIFF',[(k,before[1].get(k),after[1].get(k)) for k in set(before[1])|set(after[1]) if before[1].get(k)!=after[1].get(k)],flush=True)
            print('IMPORTS_EQUAL',before[2]==after[2],flush=True)
            # Do not silently relax the gate.
            print('ELF_EQUIVALENCE_FAIL',name,flush=True)
            failed=True
        else: print('EXACT_LOADED_BYTES_PASS',name,flush=True)
        assert not after[3],f'DWARF remains: {name}'
        diff=ns-out.stat().st_size;gain+=diff
        print(f'ELF_EQUIVALENCE_PASS {name} DWARF={sum(before[3].values())} stripped={out.stat().st_size} saved={diff} original_sha={digest(n)} stripped_sha={digest(out)}',flush=True)
print('OLD_TOTAL',sum(f.stat().st_size for f in a.values()),'NEW_TOTAL',sum(f.stat().st_size for f in b.values()),'STRIP_SAVINGS',gain,flush=True)
assert gain>100*1024*1024 and not failed
print('HTTP416_DWARF_CAUSE_AND_ELF_EQUIVALENCE_PASS')
