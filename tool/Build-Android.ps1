[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
# Keep a stable local signing identity outside the source tree. DPAPI protects the password for this Windows account.
$originalStore = $env:ATLAS_KEYSTORE
$originalPassword = $env:ATLAS_STORE_PASS
try {
    if ([bool]$originalStore -ne [bool]$originalPassword) {
        throw 'Provide both ATLAS_KEYSTORE and ATLAS_STORE_PASS, or leave both unset for local signing.'
    }
    if (!$env:ATLAS_KEYSTORE) {
        $signingDir=Join-Path $env:LOCALAPPDATA 'Family Atlas Signing'
        $keystore=Join-Path $signingDir 'family-atlas.p12'
        $secretFile=Join-Path $signingDir 'pass.dpapi'
        New-Item $signingDir -ItemType Directory -Force | Out-Null
        if ((Test-Path $secretFile) -ne (Test-Path $keystore)) {throw 'Incomplete signing identity. Restore your original signing files.'}
        if (!(Test-Path $keystore)) {
            $keytool=Get-Command keytool.exe -ErrorAction SilentlyContinue
            $toolPath=if($keytool){$keytool.Source}else{Join-Path $env:ProgramFiles 'Android\Android Studio\jbr\bin\keytool.exe'}
            if (!(Test-Path -LiteralPath $toolPath -PathType Leaf)) {throw 'Install a JDK with keytool or Android Studio before creating a signing identity.'}
            $random=New-Object 'byte[]' 36
            $generator=[Security.Cryptography.RandomNumberGenerator]::Create()
            try{$generator.GetBytes($random)}finally{$generator.Dispose()}
            $env:ATLAS_STORE_PASS=[Convert]::ToBase64String($random)
            $secure=ConvertTo-SecureString $env:ATLAS_STORE_PASS -AsPlainText -Force
            # Never publish a password without a matching, readable new key.
            $token=[guid]::NewGuid().ToString('N')
            $pendingStore=Join-Path $signingDir "$token.p12"
            $pendingSecret=Join-Path $signingDir "$token.dpapi"
            try {
                & $toolPath -genkeypair -storetype PKCS12 -keystore $pendingStore -alias atlas -keyalg RSA -keysize 3072 -validity 10000 -dname 'CN=Family Atlas' -storepass:env ATLAS_STORE_PASS
                if ($LASTEXITCODE -ne 0) {throw 'Signing identity creation failed'}
                & $toolPath -list -keystore $pendingStore -alias atlas -storepass:env ATLAS_STORE_PASS | Out-Null
                if ($LASTEXITCODE -ne 0) {throw 'Unable to verify the new signing identity'}
                $secure | ConvertFrom-SecureString | Set-Content -LiteralPath $pendingSecret
                # File.Move refuses to overwrite a pair created by a concurrent build.
                [IO.File]::Move($pendingSecret, $secretFile)
                try {
                    [IO.File]::Move($pendingStore, $keystore)
                } catch {
                    if (!(Test-Path -LiteralPath $keystore)) {
                        [IO.File]::Move($secretFile, $pendingSecret)
                    }
                    throw
                }
            } finally {
                foreach ($file in $pendingStore,$pendingSecret) {
                    if (Test-Path -LiteralPath $file) {Remove-Item -LiteralPath $file}
                }
            }
        } else {
            $secure=Get-Content $secretFile | ConvertTo-SecureString
            $env:ATLAS_STORE_PASS=[Net.NetworkCredential]::new('', $secure).Password
        }
        $env:ATLAS_KEYSTORE=$keystore
    }
    flutter build apk --release --no-pub
    if ($LASTEXITCODE -ne 0) {throw 'Android release build failed'}
} finally {
    $env:ATLAS_KEYSTORE = $originalStore
    $env:ATLAS_STORE_PASS = $originalPassword
}
