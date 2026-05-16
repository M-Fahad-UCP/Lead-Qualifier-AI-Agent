# =============================================================================
# Lead Qualifier & Auto-Responder - Test Script
# =============================================================================
# Posts a sample lead to the n8n webhook and prints the AI qualification.
# Choose a built-in persona, override individual fields, or send a raw JSON file.
# =============================================================================

param(
    [string]$WebhookUrl = "https://fahad012.app.n8n.cloud/webhook-test/lead",
    [ValidateSet("hot", "warm", "cold", "custom")]
    [string]$Persona = "hot",
    [string]$Name    = $null,
    [string]$Email   = $null,
    [string]$Company = $null,
    [string]$Phone   = $null,
    [string]$Role    = $null,
    [string]$Message = $null,
    [string]$Source  = "test-script",
    [string]$BodyFile = $null,
    [string]$OutDir  = (Join-Path $PSScriptRoot "output")
)

# --- Built-in personas ---
$personas = @{
    hot = @{
        name    = "Jordan Reeves"
        email   = "jordan.reeves@flexpoint-saas.com"
        company = "FlexPoint SaaS"
        phone   = "+1 415 555 0142"
        role    = "VP Engineering"
        message = "Hi - we are a 120-person Series B SaaS company evaluating workflow automation platforms to replace our existing Zapier setup, which is breaking under our volume. We have budget approved this quarter and need to make a decision in the next 3 weeks. Specifically interested in: rate limits at high volume, SOC 2 compliance, self-hosting options, and whether you support custom Python nodes. Can we set up a technical demo with your solutions engineer this week? My team of 4 engineers would all be on the call."
    }
    warm = @{
        name    = "Priya Sharma"
        email   = "priya@designstudio.co"
        company = "Design Studio Co"
        phone   = ""
        role    = "Marketing Manager"
        message = "I came across your product on a Reddit thread and it looks interesting. We are a small marketing agency (12 people) and currently use spreadsheets for client reporting. Could you tell me a bit more about what you do and whether it would be a fit for an agency our size? Also curious about pricing for small teams."
    }
    cold = @{
        name    = "Sam"
        email   = "sam@gmail.com"
        company = ""
        phone   = ""
        role    = ""
        message = "hey just browsing your site. what does this do exactly? is it free?"
    }
}

# --- Decide body to send ---
$body = $null

if ($BodyFile) {
    if (-not (Test-Path $BodyFile)) {
        Write-Host "ERROR: Body file not found: $BodyFile" -ForegroundColor Red
        exit 1
    }
    $body = Get-Content -Path $BodyFile -Raw | ConvertFrom-Json -AsHashtable
    Write-Host "Using raw JSON body from: $BodyFile" -ForegroundColor Cyan
}
else {
    $picked = $personas[$Persona]
    if (-not $picked -and $Persona -ne "custom") {
        Write-Host "Unknown persona: $Persona" -ForegroundColor Red
        exit 1
    }
    if (-not $picked) { $picked = $personas.hot }

    $body = @{
        name    = if ($Name)    { $Name }    else { $picked.name }
        email   = if ($Email)   { $Email }   else { $picked.email }
        company = if ($Company) { $Company } else { $picked.company }
        phone   = if ($Phone)   { $Phone }   else { $picked.phone }
        role    = if ($Role)    { $Role }    else { $picked.role }
        message = if ($Message) { $Message } else { $picked.message }
        source  = $Source
    }
    Write-Host "Persona: $Persona  ($($body.name), $($body.email))" -ForegroundColor Cyan
}

$bodyJson = $body | ConvertTo-Json -Depth 5 -Compress

Write-Host ""
Write-Host "==> POST $WebhookUrl" -ForegroundColor Yellow
Write-Host ""

# --- Send the request ---
$sw = [System.Diagnostics.Stopwatch]::StartNew()
$response = $null
$err = $null
try {
    $response = Invoke-RestMethod `
        -Uri $WebhookUrl `
        -Method Post `
        -ContentType "application/json; charset=utf-8" `
        -Body $bodyJson `
        -TimeoutSec 120 `
        -ErrorAction Stop
}
catch { $err = $_ }
$sw.Stop()
$elapsed = [math]::Round($sw.Elapsed.TotalSeconds, 2)

# --- Error path ---
if ($err) {
    Write-Host "REQUEST FAILED after $elapsed s" -ForegroundColor Red
    Write-Host "Error: $($err.Exception.Message)" -ForegroundColor Red
    if ($err.Exception.Response) {
        $sc = [int]$err.Exception.Response.StatusCode
        Write-Host "Status code: $sc" -ForegroundColor Red
        try {
            $r = New-Object System.IO.StreamReader($err.Exception.Response.GetResponseStream())
            $b = $r.ReadToEnd()
            if ($b) { Write-Host "Response body:" -ForegroundColor Red; Write-Host $b }
        } catch { }
    }
    exit 1
}

# --- Success ---
Write-Host "SUCCESS in $elapsed s" -ForegroundColor Green
Write-Host ""

# Save to disk
if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }
$ts = Get-Date -Format "yyyy-MM-dd_HHmmss"
$jsonPath = Join-Path $OutDir "lead_${Persona}_${ts}.json"
$response | ConvertTo-Json -Depth 10 | Out-File -FilePath $jsonPath -Encoding utf8
Write-Host "Saved JSON -> $jsonPath" -ForegroundColor Green
Write-Host ""

# Pretty-print
Write-Host "----- Raw JSON response -----" -ForegroundColor DarkGray
$response | ConvertTo-Json -Depth 10
Write-Host "----- End raw JSON -----" -ForegroundColor DarkGray
Write-Host ""

if ($response.success -and $response.qualification) {
    $q = $response.qualification
    $l = $response.lead

    $qualityColor = switch ($q.lead_quality) {
        "hot"  { "Red" }
        "warm" { "Yellow" }
        "cold" { "DarkGray" }
        default { "White" }
    }

    Write-Host ("=" * 70) -ForegroundColor DarkCyan
    Write-Host (" LEAD QUALIFICATION REPORT") -ForegroundColor White
    Write-Host ("=" * 70) -ForegroundColor DarkCyan
    Write-Host ""

    Write-Host "LEAD" -ForegroundColor Cyan
    Write-Host ("  Name:    " + $l.name)
    Write-Host ("  Email:   " + $l.email)
    if ($l.company) { Write-Host ("  Company: " + $l.company) }
    if ($l.role)    { Write-Host ("  Role:    " + $l.role) }
    if ($l.phone)   { Write-Host ("  Phone:   " + $l.phone) }
    Write-Host ("  Source:  " + $l.source)
    Write-Host ""

    Write-Host "QUALIFICATION" -ForegroundColor Cyan
    Write-Host -NoNewline "  Score:    "
    Write-Host ("{0}/10" -f $q.intent_score) -ForegroundColor $qualityColor -NoNewline
    Write-Host ("  ({0})" -f $q.lead_quality.ToUpper()) -ForegroundColor $qualityColor
    Write-Host ("  Urgency:  " + $q.urgency)
    Write-Host ("  Size:     " + $q.estimated_company_size)
    if ($q.role_inferred)     { Write-Host ("  Role:     " + $q.role_inferred) }
    if ($q.industry_inferred) { Write-Host ("  Industry: " + $q.industry_inferred) }
    if ($q.use_case)          { Write-Host ("  Use Case: " + $q.use_case) }
    Write-Host ""

    Write-Host "REASONING" -ForegroundColor Cyan
    Write-Host ("  " + $q.score_reasoning)
    Write-Host ""

    if ($q.buying_signals -and $q.buying_signals.Count -gt 0) {
        Write-Host "BUYING SIGNALS" -ForegroundColor Green
        foreach ($s in $q.buying_signals) { Write-Host "  + $s" -ForegroundColor Green }
        Write-Host ""
    }

    if ($q.objections_or_concerns -and $q.objections_or_concerns.Count -gt 0) {
        Write-Host "OBJECTIONS / CONCERNS" -ForegroundColor Yellow
        foreach ($o in $q.objections_or_concerns) { Write-Host "  - $o" -ForegroundColor Yellow }
        Write-Host ""
    }

    if ($q.key_talking_points -and $q.key_talking_points.Count -gt 0) {
        Write-Host "KEY TALKING POINTS" -ForegroundColor Cyan
        foreach ($p in $q.key_talking_points) { Write-Host "  - $p" }
        Write-Host ""
    }

    Write-Host "RECOMMENDED NEXT STEP" -ForegroundColor Cyan
    Write-Host ("  " + $q.next_step_recommendation) -ForegroundColor White
    Write-Host ("  Tone: " + $q.recommended_response_tone)
    if ($q.suggested_subject_line) {
        Write-Host ("  Suggested subject: " + $q.suggested_subject_line)
    }
    Write-Host ""

    if ($response.auto_replied) {
        Write-Host ("*** AUTO-REPLY SENT to " + $l.email + " ***") -ForegroundColor Green
    } else {
        Write-Host "*** Lead logged but NOT auto-replied (score below 7) ***" -ForegroundColor DarkGray
    }
    Write-Host ""
    Write-Host ("Logged to Google Sheets: " + $response.logged_to_sheet) -ForegroundColor DarkGray
    Write-Host ("Qualified at:            " + $response.qualified_at) -ForegroundColor DarkGray
}
elseif (-not $response.success) {
    Write-Host "Workflow rejected the lead:" -ForegroundColor Yellow
    Write-Host ("  message: " + $response.message)
    if ($response.errors) {
        foreach ($e in $response.errors) { Write-Host ("  - $e") }
    }
}
