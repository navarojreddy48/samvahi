# Makes the key that signs the public app. Run it once, yourself, in your own terminal.
# The key and its password go to %USERPROFILE%\SamvahiKeys, outside the project. Back that folder up: without it,
# no update can ever be installed over the released app.
$ErrorActionPreference = 'Stop'
$folder = Join-Path $env:USERPROFILE 'SamvahiKeys'
$store = Join-Path $folder 'samvahi-release.p12'
if (Test-Path $store) { throw "A key already exists at $store. It was not touched." }
$keytool = 'D:\Development\AndroidStudio\jbr\bin\keytool.exe'

function Read-Plain($prompt) {
    $secure = Read-Host $prompt -AsSecureString
    [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))
}
$password = Read-Plain 'Choose a password (12 or more letters and digits)'
if ($password -notmatch '^[A-Za-z0-9]{12,}$') { throw 'Use at least 12 letters and digits, nothing else.' }
if ($password -cne (Read-Plain 'Type it again')) { throw 'The two did not match.' }

New-Item -ItemType Directory -Force $folder | Out-Null
$env:SAMVAHI_PASS = $password
try {
    & $keytool -genkeypair -keystore $store -storetype PKCS12 -alias samvahi -keyalg RSA -keysize 4096 -validity 10000 -dname 'CN=Samvahi' -storepass:env SAMVAHI_PASS
    if ($LASTEXITCODE -ne 0) { throw 'keytool failed.' }
    [IO.File]::WriteAllText((Join-Path $folder 'key.properties'), "storeFile=samvahi-release.p12`npassword=$password`n")
} finally { Remove-Item Env:SAMVAHI_PASS }
Write-Host "Done. Now copy the folder $folder somewhere safe off this PC."
