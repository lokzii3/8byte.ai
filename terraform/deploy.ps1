param([ValidateSet('plan','apply','output','destroy')] [string]$Action = 'plan')
$ErrorActionPreference = 'Stop'
function Invoke-Infra {
    Get-Command docker -ErrorAction Stop | Out-Null
    # Windows PowerShell wraps redirected native stderr in error records.
    $ErrorActionPreference = 'Continue'
    $output = docker run --rm -v "${PSScriptRoot}:/infra" -v "${HOME}/.aws:/root/.aws:ro" -w /infra hashicorp/terraform:1.12.2 @args 2>&1 |
        ForEach-Object { Write-Host "$_"; "$_" }
    if ($LASTEXITCODE) {
        $code = $LASTEXITCODE
        $details = ($output | Where-Object { $_ -notmatch "What's next:|Debug this container" } | Select-Object -Last 15) -join [Environment]::NewLine
        throw "Terraform $($args[0]) failed (exit $code).`n$details"
    }
}
Invoke-Infra init -no-color
if ($Action -eq 'output') { Invoke-Infra output github_variables; return }
if ($Action -eq 'plan') { Invoke-Infra plan -no-color; return }
if ($Action -eq 'destroy') {
    Invoke-Infra plan -no-color -destroy '-out=changes.tfplan'
} else {
    Invoke-Infra plan -no-color '-out=changes.tfplan'
}
if ((Read-Host "Type $Action to confirm the displayed plan") -eq $Action) {
    Invoke-Infra apply -no-color changes.tfplan
}
