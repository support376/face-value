# Gwansang Face Analysis - Server + API Proxy

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$ErrorActionPreference = "Stop"
$port = 8765
$root = $PSScriptRoot
if (-not $root) { $root = (Get-Location).Path }

# Load .env
$envVars = @{}
$envFile = Join-Path $root ".env"
if (Test-Path $envFile) {
    Get-Content $envFile -Encoding UTF8 | ForEach-Object {
        if ($_ -match '^\s*([^#=\s][^=]*?)\s*=\s*(.*?)\s*$') {
            $envVars[$Matches[1]] = $Matches[2]
        }
    }
}

Write-Host "=========================================" -ForegroundColor Cyan
Write-Host " Gwansang HTTP Server + API Proxy" -ForegroundColor Cyan
Write-Host "=========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Root: $root" -ForegroundColor Gray
Write-Host "Port: $port" -ForegroundColor Gray
Write-Host ""
$openaiOk = $envVars.ContainsKey('OPENAI_API_KEY') -and $envVars['OPENAI_API_KEY'].StartsWith('sk-') -and ($envVars['OPENAI_API_KEY'].Length -gt 20)
$claudeOk = $envVars.ContainsKey('ANTHROPIC_API_KEY') -and $envVars['ANTHROPIC_API_KEY'].StartsWith('sk-ant') -and ($envVars['ANTHROPIC_API_KEY'].Length -gt 20)
$openaiMsg = if ($openaiOk) { "[OK]" } else { "[MISSING - edit .env]" }
$claudeMsg = if ($claudeOk) { "[OK]" } else { "[MISSING - edit .env]" }
$openaiColor = if ($openaiOk) { "Green" } else { "Yellow" }
$claudeColor = if ($claudeOk) { "Green" } else { "Yellow" }
Write-Host ("OpenAI API key:    " + $openaiMsg) -ForegroundColor $openaiColor
Write-Host ("Anthropic API key: " + $claudeMsg) -ForegroundColor $claudeColor
$replicateOkInit = $envVars.ContainsKey('REPLICATE_API_TOKEN') -and $envVars['REPLICATE_API_TOKEN'].StartsWith('r8_') -and ($envVars['REPLICATE_API_TOKEN'].Length -gt 20)
$replicateMsg = if ($replicateOkInit) { "[OK]" } else { "[MISSING - edit .env]" }
$replicateColor = if ($replicateOkInit) { "Green" } else { "Yellow" }
Write-Host ("Replicate token:   " + $replicateMsg) -ForegroundColor $replicateColor
Write-Host ""

# Find first available port in range
$origPort = $port
$found = $false
for ($p = $origPort; $p -le ($origPort + 15); $p++) {
    $busy = $false
    try {
        $tcp = New-Object System.Net.Sockets.TcpClient
        $tcp.Connect("127.0.0.1", $p)
        $tcp.Close()
        $busy = $true
    } catch { }
    if (-not $busy) { $port = $p; $found = $true; break }
}
if (-not $found) {
    Write-Host "[ERROR] No available port in $origPort-$($origPort+15)" -ForegroundColor Red
    Write-Host "       Restart the PC to clear stuck system port reservations." -ForegroundColor Yellow
    Read-Host "Press Enter to exit"
    exit 1
}
if ($port -ne $origPort) {
    Write-Host "[INFO] Port $origPort was busy, using $port instead" -ForegroundColor Yellow
    Write-Host ""
}

$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://localhost:$port/")
$listener.Prefixes.Add("http://127.0.0.1:$port/")

function Invoke-OpenAIVision($base64Image) {
    $apiKey = $envVars['OPENAI_API_KEY']
    $model = if ($envVars['OPENAI_VISION_MODEL']) { $envVars['OPENAI_VISION_MODEL'] } else { 'gpt-4o-mini' }
    $headers = @{ "Authorization" = "Bearer $apiKey"; "Content-Type" = "application/json" }
    $promptText = "Describe this person face in detail for AI illustrator. Output ONLY comma-separated visual attributes in English: gender, approximate age, face shape, hair, eyebrows, eyes, nose, mouth, distinctive features. Be specific."
    $payload = @{
        model = $model; max_tokens = 600
        messages = @(@{ role = "user"; content = @(
            @{ type = "text"; text = $promptText },
            @{ type = "image_url"; image_url = @{ url = "data:image/jpeg;base64,$base64Image" } }
        )})
    } | ConvertTo-Json -Depth 10 -Compress
    $bodyBytes = [System.Text.Encoding]::UTF8.GetBytes($payload)
    $resp = Invoke-WebRequest -Uri "https://api.openai.com/v1/chat/completions" -Method Post -Headers $headers -Body $bodyBytes -TimeoutSec 60 -UseBasicParsing -ContentType "application/json; charset=utf-8"
    if ($resp.Content -is [byte[]]) { $respJson = [System.Text.Encoding]::UTF8.GetString($resp.Content) } else { $respJson = [System.Text.Encoding]::UTF8.GetString([System.Text.Encoding]::GetEncoding("ISO-8859-1").GetBytes($resp.Content)) }
    $obj = $respJson | ConvertFrom-Json
    return $obj.choices[0].message.content
}

function Invoke-OpenAIImage($description) {
    $apiKey = $envVars['OPENAI_API_KEY']
    $model = if ($envVars['OPENAI_IMAGE_MODEL']) { $envVars['OPENAI_IMAGE_MODEL'] } else { 'gpt-image-1' }
    $size = if ($envVars['OPENAI_IMAGE_SIZE']) { $envVars['OPENAI_IMAGE_SIZE'] } else { '1024x1024' }
    $quality = if ($envVars['OPENAI_IMAGE_QUALITY']) { $envVars['OPENAI_IMAGE_QUALITY'] } else { 'medium' }
    $prompt = "Traditional Korean Joseon dynasty portrait painting (mukhwa style) of a person with these features: $description. Hand-painted ink and light color on rice paper, classical East Asian portraiture of 17-19th century Korea. Subject wearing traditional hanbok and black gat hat. Centered, facing forward, calm dignified expression. Visible brushstrokes, ink wash. Off-white aged paper background. NO text, NO chinese characters, NO signature, NO writing. Highly detailed realistic face within painted style."
    $headers = @{ "Authorization" = "Bearer $apiKey"; "Content-Type" = "application/json" }
    $obj = @{ model = $model; prompt = $prompt; size = $size; n = 1 }
    if ($model -eq 'gpt-image-1') { $obj['quality'] = $quality } else { $obj['response_format'] = 'b64_json' }
    $payload = $obj | ConvertTo-Json -Depth 10 -Compress
    $bodyBytes = [System.Text.Encoding]::UTF8.GetBytes($payload)
    $resp = Invoke-WebRequest -Uri "https://api.openai.com/v1/images/generations" -Method Post -Headers $headers -Body $bodyBytes -TimeoutSec 180 -UseBasicParsing -ContentType "application/json; charset=utf-8"
    if ($resp.Content -is [byte[]]) { $respJson = [System.Text.Encoding]::UTF8.GetString($resp.Content) } else { $respJson = [System.Text.Encoding]::UTF8.GetString([System.Text.Encoding]::GetEncoding("ISO-8859-1").GetBytes($resp.Content)) }
    $obj2 = $respJson | ConvertFrom-Json
    return $obj2.data[0].b64_json
}

function Invoke-ClaudeAnalysis($measurements, $sajuInfo, $userInfo, $faceDescription) {
    $apiKey = $envVars['ANTHROPIC_API_KEY']
    $model = if ($envVars['ANTHROPIC_MODEL']) { $envVars['ANTHROPIC_MODEL'] } else { 'claude-sonnet-4-5' }
    $headers = @{ "x-api-key" = $apiKey; "anthropic-version" = "2023-06-01"; "Content-Type" = "application/json" }
    $promptFile = Join-Path $root "claude-prompt.txt"
    $promptTemplate = Get-Content $promptFile -Raw -Encoding UTF8
    $prompt = $promptTemplate `
        -replace '\{NAME\}', $userInfo.name `
        -replace '\{GENDER\}', $userInfo.gender `
        -replace '\{BIRTH\}', $userInfo.birth `
        -replace '\{TIME\}', $userInfo.time `
        -replace '\{ZODIAC\}', $userInfo.zodiac `
        -replace '\{STAR\}', $userInfo.star `
        -replace '\{FACE_DESC\}', $faceDescription `
        -replace '\{MEASUREMENTS\}', $measurements `
        -replace '\{SAJU\}', $sajuInfo
    $payload = @{
        model = $model; max_tokens = 3000
        messages = @(@{ role = "user"; content = $prompt })
    } | ConvertTo-Json -Depth 10 -Compress
    # UTF-8 강제: body를 UTF-8 bytes로, response도 UTF-8 raw decode
    $bodyBytes = [System.Text.Encoding]::UTF8.GetBytes($payload)
    $resp = Invoke-WebRequest -Uri "https://api.anthropic.com/v1/messages" -Method Post -Headers $headers -Body $bodyBytes -TimeoutSec 120 -UseBasicParsing -ContentType "application/json; charset=utf-8"
    if ($resp.Content -is [byte[]]) { $respJson = [System.Text.Encoding]::UTF8.GetString($resp.Content) } else { $respJson = [System.Text.Encoding]::UTF8.GetString([System.Text.Encoding]::GetEncoding("ISO-8859-1").GetBytes($resp.Content)) }
    $obj = $respJson | ConvertFrom-Json
    return $obj.content[0].text
}

function Invoke-ReplicateInstantID($base64Image) {
    $apiKey = $envVars['REPLICATE_API_TOKEN']
    $model = if ($envVars['REPLICATE_INSTANTID_MODEL']) { $envVars['REPLICATE_INSTANTID_MODEL'] } else { 'zsxkib/instant-id' }

    $prompt = "Traditional Korean Joseon dynasty portrait painting (mukhwa style), wearing traditional hanbok and black gat hat, hand-painted ink and light color on rice paper, classical East Asian portraiture of 17-19th century Korea, centered, facing forward, calm dignified expression, visible brushstrokes, ink wash, off-white aged paper background, highly detailed realistic face, no text, no chinese characters, no signature, photographic likeness within painted style"
    $negPrompt = "lowres, bad anatomy, bad hands, text, error, missing fingers, extra digit, cropped, worst quality, low quality, normal quality, jpeg artifacts, signature, watermark, username, blurry, modern clothes, sunglasses, multiple people"

    $headers = @{
        "Authorization" = "Token $apiKey"
        "Content-Type" = "application/json"
        "Prefer" = "wait=60"
    }

    # version hash 필수 (community model)
    $version = $envVars['REPLICATE_INSTANTID_VERSION']
    if (-not $version) {
        # 없으면 자동 조회 (latest)
        $modelHeaders = @{ "Authorization" = "Token $apiKey" }
        $modelResp = Invoke-WebRequest -Uri "https://api.replicate.com/v1/models/$model" -Headers $modelHeaders -UseBasicParsing -TimeoutSec 30
        if ($modelResp.Content -is [byte[]]) { $modelJson = [System.Text.Encoding]::UTF8.GetString($modelResp.Content) } else { $modelJson = [System.Text.Encoding]::UTF8.GetString([System.Text.Encoding]::GetEncoding("ISO-8859-1").GetBytes($modelResp.Content)) }
        $version = ($modelJson | ConvertFrom-Json).latest_version.id
    }

    $payload = @{
        version = $version
        input = @{
            image = "data:image/jpeg;base64,$base64Image"
            prompt = $prompt
            negative_prompt = $negPrompt
            num_inference_steps = 30
            guidance_scale = 5
            ip_adapter_scale = 0.8
            controlnet_conditioning_scale = 0.8
        }
    } | ConvertTo-Json -Depth 10 -Compress

    $bodyBytes = [System.Text.Encoding]::UTF8.GetBytes($payload)
    $resp = Invoke-WebRequest -Uri "https://api.replicate.com/v1/predictions" -Method Post -Headers $headers -Body $bodyBytes -TimeoutSec 90 -UseBasicParsing -ContentType "application/json; charset=utf-8"
    if ($resp.Content -is [byte[]]) { $respJson = [System.Text.Encoding]::UTF8.GetString($resp.Content) } else { $respJson = [System.Text.Encoding]::UTF8.GetString([System.Text.Encoding]::GetEncoding("ISO-8859-1").GetBytes($resp.Content)) }
    $obj = $respJson | ConvertFrom-Json

    # Determine output
    $outputUrl = $null
    if ($obj.output) {
        if ($obj.output -is [array]) { $outputUrl = $obj.output[0] } else { $outputUrl = $obj.output }
    }

    # Polling if still running
    if (-not $outputUrl -and $obj.id) {
        $predId = $obj.id
        $statusHeaders = @{ "Authorization" = "Token $apiKey" }
        for ($i = 0; $i -lt 45; $i++) {
            Start-Sleep -Seconds 2
            try {
                $statusResp = Invoke-WebRequest -Uri "https://api.replicate.com/v1/predictions/$predId" -Headers $statusHeaders -UseBasicParsing -TimeoutSec 30
                if ($statusResp.Content -is [byte[]]) { $statusJson = [System.Text.Encoding]::UTF8.GetString($statusResp.Content) } else { $statusJson = [System.Text.Encoding]::UTF8.GetString([System.Text.Encoding]::GetEncoding("ISO-8859-1").GetBytes($statusResp.Content)) }
                $statusObj = $statusJson | ConvertFrom-Json
                Write-Host ("    [poll] " + $statusObj.status) -ForegroundColor DarkGray
                if ($statusObj.status -eq "succeeded") {
                    if ($statusObj.output -is [array]) { $outputUrl = $statusObj.output[0] } else { $outputUrl = $statusObj.output }
                    break
                } elseif ($statusObj.status -eq "failed" -or $statusObj.status -eq "canceled") {
                    throw "Replicate prediction failed: $($statusObj.error)"
                }
            } catch {
                throw $_
            }
        }
    }

    if (-not $outputUrl) {
        throw "Replicate timeout - no output URL received"
    }
    return $outputUrl
}

function Send-Json($res, $obj, $status = 200) {
    $res.StatusCode = $status
    $res.ContentType = "application/json; charset=utf-8"
    $json = $obj | ConvertTo-Json -Depth 20 -Compress
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
    $res.ContentLength64 = $bytes.Length
    $res.OutputStream.Write($bytes, 0, $bytes.Length)
}

function Read-RequestBody($req) {
    $reader = New-Object System.IO.StreamReader($req.InputStream, [System.Text.Encoding]::UTF8)
    $body = $reader.ReadToEnd()
    $reader.Close()
    return $body
}

try {
    $listener.Start()
    Write-Host "[OK] Server started" -ForegroundColor Green
    Write-Host "     http://localhost:$port/" -ForegroundColor Yellow
    Write-Host ""
    Write-Host "Opening browser in 3 seconds..." -ForegroundColor Gray
    Start-Job -ScriptBlock { param($url) Start-Sleep -Seconds 3; Start-Process $url } -ArgumentList "http://localhost:$port/" | Out-Null
    Write-Host ""
    Write-Host "Stop: Ctrl+C or close this window" -ForegroundColor Gray
    Write-Host "-----------------------------------------" -ForegroundColor Gray

    $mime = @{
        ".html" = "text/html; charset=utf-8"; ".js" = "application/javascript; charset=utf-8"
        ".mjs" = "application/javascript; charset=utf-8"; ".css" = "text/css; charset=utf-8"
        ".json" = "application/json; charset=utf-8"; ".png" = "image/png"
        ".jpg" = "image/jpeg"; ".jpeg" = "image/jpeg"; ".svg" = "image/svg+xml"
        ".ico" = "image/x-icon"; ".wasm" = "application/wasm"
    }

    while ($listener.IsListening) {
        try {
            $ctx = $listener.GetContext()
            $req = $ctx.Request
            $res = $ctx.Response
            Add-Type -AssemblyName System.Web -ErrorAction SilentlyContinue
            $path = [System.Web.HttpUtility]::UrlDecode($req.Url.LocalPath)
            if ($path -eq "/" -or $path -eq "") { $path = "/app.html" }

            $res.Headers.Add("Access-Control-Allow-Origin", "*")
            $res.Headers.Add("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
            $res.Headers.Add("Access-Control-Allow-Headers", "Content-Type")
            if ($req.HttpMethod -eq "OPTIONS") { $res.StatusCode = 204; $res.Close(); continue }

            if ($path.StartsWith("/api/")) {
                $body = Read-RequestBody $req
                $data = $null
                try { $data = $body | ConvertFrom-Json } catch { }
                try {
                    if ($path -eq "/api/vision") {
                        Write-Host ("  POST " + $path) -ForegroundColor Cyan
                        Send-Json $res @{ description = (Invoke-OpenAIVision $data.image) }
                    } elseif ($path -eq "/api/image") {
                        Write-Host ("  POST " + $path) -ForegroundColor Cyan
                        Send-Json $res @{ image_b64 = (Invoke-OpenAIImage $data.description) }
                    } elseif ($path -eq "/api/twin-instantid") {
                        Write-Host ("  POST " + $path) -ForegroundColor Cyan
                        Send-Json $res @{ image_url = (Invoke-ReplicateInstantID $data.image) }
                    } elseif ($path -eq "/api/analyze") {
                        Write-Host ("  POST " + $path) -ForegroundColor Cyan
                        Send-Json $res @{ analysis = (Invoke-ClaudeAnalysis $data.measurements $data.saju $data.user $data.faceDescription) }
                    } elseif ($path -eq "/api/health") {
                        $replicateOk = $envVars.ContainsKey('REPLICATE_API_TOKEN') -and $envVars['REPLICATE_API_TOKEN'].StartsWith('r8_') -and ($envVars['REPLICATE_API_TOKEN'].Length -gt 20)
                        Send-Json $res @{ ok = $true; openai = $openaiOk; anthropic = $claudeOk; replicate = $replicateOk }
                    } else {
                        Send-Json $res @{ error = "Unknown endpoint" } 404
                    }
                } catch {
                    $errMsg = $_.Exception.Message
                    Write-Host ("  ERR " + $path + " - " + $errMsg) -ForegroundColor Red
                    try {
                        $errResp = $_.Exception.Response
                        if ($errResp) {
                            $errStream = $errResp.GetResponseStream()
                            $errReader = New-Object System.IO.StreamReader($errStream)
                            $errBody = $errReader.ReadToEnd()
                            $shortBody = $errBody.Substring(0, [Math]::Min(400, $errBody.Length))
                            Write-Host ("       " + $shortBody) -ForegroundColor DarkRed
                            $errMsg = $errMsg + " | " + $shortBody
                        }
                    } catch { }
                    Send-Json $res @{ error = $errMsg } 500
                }
                $res.Close()
                continue
            }

            $file = Join-Path $root $path.TrimStart("/").Replace("/", "\")
            if (Test-Path $file -PathType Leaf) {
                $ext = [System.IO.Path]::GetExtension($file).ToLower()
                $ct = if ($mime.ContainsKey($ext)) { $mime[$ext] } else { "application/octet-stream" }
                $res.ContentType = $ct
                $bytes = [System.IO.File]::ReadAllBytes($file)
                $res.ContentLength64 = $bytes.Length
                $res.OutputStream.Write($bytes, 0, $bytes.Length)
                Write-Host ("  200  " + $path) -ForegroundColor DarkGreen
            } else {
                $msg = [System.Text.Encoding]::UTF8.GetBytes("404 Not Found: $path")
                $res.ContentType = "text/plain; charset=utf-8"
                $res.ContentLength64 = $msg.Length
                $res.OutputStream.Write($msg, 0, $msg.Length)
                Write-Host ("  404  " + $path) -ForegroundColor DarkYellow
            }
            $res.Close()
        } catch {
            Write-Host ("  Request error: " + $_.Exception.Message) -ForegroundColor Red
        }
    }
} catch {
    Write-Host ("[ERROR] " + $_.Exception.Message) -ForegroundColor Red
    Read-Host "Press Enter to exit"
} finally {
    if ($listener -and $listener.IsListening) { $listener.Stop() }
    Get-Job | Remove-Job -Force -ErrorAction SilentlyContinue
}
