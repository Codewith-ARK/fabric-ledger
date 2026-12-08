import hashlib, pathlib, shutil, sys, zipfile
root=pathlib.Path(sys.argv[1]); out=pathlib.Path(sys.argv[2]); out.mkdir(parents=True,exist_ok=True)
for platform in ('windows','web'):
    source=root/f'fabric-ledger-{platform}'
    if not source.is_dir(): raise SystemExit(f'Missing {source}')
    with zipfile.ZipFile(out/f'fabric-ledger-{platform}.zip','w',zipfile.ZIP_DEFLATED) as z:
        for p in sorted(source.rglob('*')):
            if p.is_file():
                if platform=="web" and p==source/"index.html":
                    import re
                    z.writestr("index.html",re.sub(r'<base href="[^"]*">','<base href="/">',p.read_text(),count=1))
                else: z.write(p,p.relative_to(source))
    if platform=='windows' and not list(source.glob('*.exe')): raise SystemExit('Windows EXE missing')
    if platform=='web' and not (source/'index.html').is_file(): raise SystemExit('Web index missing')
a=list((root/'fabric-ledger-android').rglob('*.apk'))
if len(a)!=1: raise SystemExit('Expected exactly one APK')
shutil.copyfile(a[0],out/'fabric-ledger-android.apk')
(out/'checksums.txt').write_text(''.join(f'{hashlib.file_digest(p.open("rb"),"sha256").hexdigest()}  {p.name}\n' for p in sorted(out.iterdir()) if p.suffix in ('.apk','.zip')))
