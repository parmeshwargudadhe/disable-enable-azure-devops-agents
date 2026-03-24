# Suppress analyzer warning (optional)
Write-Output "=== Azure DevOps Agent Drain Test ==="

# ==============================
# CONFIG
# ==============================
$org     = "parmeshwargudadhe"
$poolId  = "11"
$agentId = "37"

# ⚠️ TEMP ONLY — REMOVE AFTER TESTING
$pat = ""

if ([string]::IsNullOrEmpty($pat)) {
    Write-Error "❌ PAT not provided"
    exit
}

# ==============================
# AUTH
# ==============================
$base64AuthInfo = [Convert]::ToBase64String(
    [Text.Encoding]::ASCII.GetBytes(":$pat")
)

$headers = @{
    Authorization = "Basic $base64AuthInfo"
    "Content-Type" = "application/json"
}

# ==============================
# BUILD URIs
# ==============================
$agentUri = "https://dev.azure.com/{0}/_apis/distributedtask/pools/{1}/agents/{2}?api-version=7.0" -f $org, $poolId, $agentId

$agentUriWithRequest = "https://dev.azure.com/{0}/_apis/distributedtask/pools/{1}/agents/{2}?includeAssignedRequest=true&api-version=7.0" -f $org, $poolId, $agentId

# ==============================
# VERIFY AGENT
# ==============================
try {
    $agentInfo = Invoke-RestMethod -Method Get `
        -Uri $agentUri `
        -Headers $headers

    Write-Output "🎯 Target Agent: $($agentInfo.name)"
    Write-Output "Status: $($agentInfo.status)"
}
catch {
    Write-Error "❌ Failed to fetch agent details"

    if ($null -ne $_.Exception.Response) {
        $reader = New-Object System.IO.StreamReader($_.Exception.Response.GetResponseStream())
        Write-Output $reader.ReadToEnd()
    }

    exit
}

# ==============================
# STEP 1: Disable Agent (Drain Mode)
# ==============================
Write-Output "`nDisabling agent (drain mode)..."

$disableBody = @{
    id = $agentId
    enabled = $false
} | ConvertTo-Json

try {
    Invoke-RestMethod -Method Put `
        -Uri $agentUri `
        -Headers $headers `
        -Body $disableBody

    Write-Output "✅ Agent successfully disabled"
}
catch {
    Write-Error "❌ Failed to disable agent"

    Write-Output "Exception:"
    Write-Output $_.Exception.Message

    if ($null -ne $_.Exception.Response) {
        $reader = New-Object System.IO.StreamReader($_.Exception.Response.GetResponseStream())
        $responseBody = $reader.ReadToEnd()
        Write-Output "API Response:"
        Write-Output $responseBody
    }

    exit
}

Write-Output "Waiting for running job to finish..."

# ==============================
# STEP 2: Wait for job completion
# ==============================
do {
    try {
        $response = Invoke-RestMethod -Method Get `
            -Uri $agentUriWithRequest `
            -Headers $headers
    }
    catch {
        Write-Error "❌ Failed to check agent status"
        exit
    }

    $assigned = $response.assignedRequest

    if ($null -ne $assigned) {
        Write-Output "⏳ Job still running... waiting 30 seconds"
        Start-Sleep -Seconds 30
    }

} while ($null -ne $assigned)

# ==============================
# STEP 3: Safe point reached
# ==============================
Write-Output ""
Write-Output "======================================="
Write-Output "✅ Agent is now IDLE"
Write-Output "👉 SAFE TO START CLEANUP HERE"
Write-Output "======================================="

# ==============================
# STEP 4: Re-enable Agent
# ==============================
Write-Output "`nRe-enabling agent..."

$enableBody = @{
    id = $agentId
    enabled = $true
} | ConvertTo-Json

try {
    Invoke-RestMethod -Method Put `
        -Uri $agentUri `
        -Headers $headers `
        -Body $enableBody

    Write-Output "✅ Agent successfully re-enabled"
}
catch {
    Write-Error "❌ Failed to re-enable agent"

    Write-Output "Exception:"
    Write-Output $_.Exception.Message

    if ($null -ne $_.Exception.Response) {
        $reader = New-Object System.IO.StreamReader($_.Exception.Response.GetResponseStream())
        $responseBody = $reader.ReadToEnd()
        Write-Output "API Response:"
        Write-Output $responseBody
    }

    exit
}

Write-Output "`n=== TEST COMPLETE ==="
