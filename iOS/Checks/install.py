"""GTD Studio development install. Only public certificate metadata is read."""
from pathlib import Path
import hashlib, os, re, json, ssl, subprocess as sp, sys, tempfile

root=Path(__file__).resolve().parents[1]
project="GTDStudio.xcodeproj"

def output(*args):
    return sp.check_output(args,text=True,stderr=sp.PIPE)

def fallback(reason):
    print(reason)
    print("In Xcode select GTDStudio > Signing & Capabilities > Team.")
    print("Choose your iPhone 17 as the run destination and press Command-R.")
    sp.run(["open",project])
    raise SystemExit(1)

def phones():
    rows=json.loads(output("xcrun","xcdevice","list","--timeout","8"))
    return {d["identifier"]:d for d in rows if d.get("platform")=="com.apple.platform.iphoneos"
            and d.get("available") and not d.get("simulator")
            and d.get("interface")=="usb" and d.get("modelName","").startswith("iPhone 17")
            and re.fullmatch("[0-9A-Fa-f-]{24,40}",d.get("identifier",""))}

def teams():
    info=output("security","find-identity","-v","-p","codesigning")
    valid=set(re.findall(r'\b([0-9A-Fa-f]{40})\s+"Apple Development:',info))
    valid={v.upper() for v in valid}
    if not valid:return []
    certs=output("security","find-certificate","-a","-c","Apple Development:","-p")
    found=set()
    for cert in re.findall("-----BEGIN CERTIFICATE-----.*?-----END CERTIFICATE-----",certs,re.S):
        fingerprint=hashlib.sha1(ssl.PEM_cert_to_DER_cert(cert)).hexdigest().upper()
        if fingerprint not in valid:continue
        subject=sp.check_output(["openssl","x509","-noout","-subject","-nameopt","RFC2253"],input=cert+"\n",text=True)
        match=re.search(r'(?:^|,)OU=([A-Z0-9]{10})(?:,|$)',subject)
        if match:found.add(match.group(1))
    return sorted(found)

def install():
    os.chdir(root)
    print("Checking for an unlocked, trusted iPhone 17 over USB…",flush=True)
    choices=phones()
    if len(choices)!=1:
        fallback("Connect just one iPhone 17 over USB, unlock it and accept Trust if prompted.")
    udid,device=next(iter(choices.items()))
    print("Found",device['modelName'],device.get('name',''))
    available=teams()
    if len(available)!=1:
        fallback("Select your signing team in Xcode. Automatic setup requires one usable Apple Development team.")
    team=available[0]
    bundle="com.jeremytie.gtdstudio.phone.t"+team.lower()
    with tempfile.TemporaryDirectory(prefix="GTDStudio-") as work:
        build=["xcrun","xcodebuild","-project",project,"-scheme","GTDStudio","-configuration","Debug",
               "-destination","platform=iOS,id="+udid,"-derivedDataPath",work,
               "-allowProvisioningUpdates","-allowProvisioningDeviceRegistration",
               "DEVELOPMENT_TEAM="+team,"PRODUCT_BUNDLE_IDENTIFIER="+bundle,"build"]
        print("Building and signing locally with Xcode…",flush=True)
        log=root/"iPhone-build.log"
        with log.open('w') as stream:
            result=sp.run(build,stdout=stream,stderr=sp.STDOUT)
        transcript=log.read_text(errors="replace")
        diagnostics=[line for line in transcript.splitlines()
                     if re.search(r"(?i)(?:^|\s)(?:warning|error|fatal error):",line)]
        if diagnostics:
            print("\n".join(diagnostics[:25]))
        if result.returncode:
            print(transcript[-1800:])
            fallback("Build failed. See iPhone-build.log for details.")
        if diagnostics:
            print("Xcode finished with diagnostics. Installation stopped. See iPhone-build.log.")
            raise SystemExit(1)
        app=Path(work)/"Build/Products/Debug-iphoneos/GTDStudio.app"
        if not app.is_dir():fallback("Xcode did not produce the expected device build.")
        sp.run(["codesign","--verify","--strict",str(app)],check=True)
        sp.run(["xcrun","devicectl","device","install","app","--device",udid,str(app)],check=True)
        print("Installed GTD Studio. Launching…",flush=True)
        result=sp.run(["xcrun","devicectl","device","process","launch","--device",udid,bundle])
        if result.returncode:print("Open GTD Studio on the iPhone after completing developer trust prompts.")
        else:print("Launched. Start with Explore offline demo.")

if __name__=="__main__":
    try:install()
    except (OSError,sp.CalledProcessError,ValueError) as e:
        fallback("Setup could not finish automatically: "+str(e))
