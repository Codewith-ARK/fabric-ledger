"""Apply metadata after Flutter runner generation; preserve existing app ID."""
from pathlib import Path
import sys, re, shutil, xml.etree.ElementTree as ET
platform=sys.argv[1]
if platform=='android':
    p=Path('android/app/src/main/AndroidManifest.xml')
    ns='http://schemas.android.com/apk/res/android'; ET.register_namespace('android',ns)
    tree=ET.parse(p); root=tree.getroot(); app=root.find('application'); app.set('{'+ns+'}label','Fabric Ledger'); app.set('{'+ns+'}usesCleartextTraffic','false'); tree.write(p,encoding='utf-8',xml_declaration=True)
    for density in ("mdpi", "hdpi", "xhdpi", "xxhdpi", "xxxhdpi"):
        icon=Path(f"android/app/src/main/res/mipmap-{density}/ic_launcher.png")
        if icon.is_file(): shutil.copyfile(f"branding/android-{density}.png",icon)
    # Preserve package identity, activities, and plugin declarations.
    gradle=next((p for p in [Path('android/app/build.gradle.kts'),Path('android/app/build.gradle')] if p.exists()),None)
    if not gradle: raise SystemExit('Android Gradle file missing')
    print('Existing Android application ID:',re.findall(r'applicationId\s*=?\s*[\"\']([^\"\']+)',gradle.read_text()))
elif platform=='windows':
    p=Path('windows/runner/Runner.rc'); s=p.read_text(encoding='utf-8-sig')
    values={'CompanyName':'Fabric Ledger','FileDescription':'Fabric Ledger - Textile Inventory','InternalName':'fabric_ledger','ProductName':'Fabric Ledger','LegalCopyright':'Copyright Fabric Ledger contributors'}
    for key,value in values.items():
        s,n=re.subn(r'(VALUE\s+"'+key+r'"\s*,\s*")[^"\n]*',lambda m:m[1]+value+r'\0',s)
        if n!=1: raise SystemExit(f'Missing or ambiguous Windows metadata: {key}')
    p.write_text(s,encoding='utf-8')
    icon=Path('windows/runner/resources/app_icon.ico')
    if icon.is_file(): shutil.copyfile('branding/app-icon.ico',icon)
    p=Path('windows/runner/main.cpp'); s=p.read_text(); s=s.replace('L"fabric_ledger"','L"Fabric Ledger"'); p.write_text(s)
else: raise SystemExit('Unknown platform')
