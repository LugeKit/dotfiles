# Import the Chocolatey Profile that contains the necessary code to enable
# tab-completions to function for `choco`.
# Be aware that if you are missing these lines from your profile, tab completion
# for `choco` will not function.
# See https://ch0.co/tab-completion for details.
$ChocolateyProfile = "$env:ChocolateyInstall\helpers\chocolateyProfile.psm1"
if (Test-Path($ChocolateyProfile)) {
  Import-Module "$ChocolateyProfile"
}

[cultureinfo]::CurrentUICulture = 'en-US'

Set-PSReadlineKeyHandler -Key Tab -Function MenuComplete
Set-Alias -Name kg -Value kgrep

Import-Module posh-git -ErrorAction SilentlyContinue

. (Join-Path $PSScriptRoot 'git-prompt.ps1')

function Prompt {
  $lastSuccess = $?
  $previousExitCode = $global:LASTEXITCODE

  $location = Get-Location
  $homePattern = "^$([regex]::Escape($env:USERPROFILE))"
  $pathDisplay = "$location" -replace $homePattern, '~'
  $gitSegment = Get-GitPromptSegment -Location $location

  if ($Host.UI.SupportsVirtualTerminal) {
    $esc = [char]27
    $pathColor = "$esc[34m"
    $indicatorColor = if ($lastSuccess) { "$esc[32m" } else { "$esc[31m" }
    $reset = "$esc[0m"
    $result = "$pathColor$pathDisplay$reset$gitSegment $indicatorColor>$reset "
  } else {
    $result = "$pathDisplay$gitSegment > "
  }

  $global:LASTEXITCODE = $previousExitCode
  $result
}

function proxy_on {
  $env:ALL_PROXY = "socks5://127.0.0.1:8889"
}

function proxy_off {
  $env:ALL_PROXY = ""
}

function which {
  param (
    [Parameter(Mandatory, HelpMessage = "Please provide a valid command")]
    $command
  )
  Get-Command -Name $command | Select-Object -ExpandProperty Source
}

function cdproject {
  Set-Location D:/projects/
}
