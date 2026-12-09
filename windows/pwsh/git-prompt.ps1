$script:GitExecutable = (Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source

function Test-InGitWorkTree {
  param (
    [Parameter(Mandatory)]
    [string] $Path
  )

  if ($env:GIT_DIR) {
    return $true
  }

  # A .git file also marks linked worktrees and submodules.
  $directory = $Path
  while ($directory) {
    if (Test-Path -LiteralPath (Join-Path $directory '.git')) {
      return $true
    }
    $directory = Split-Path -LiteralPath $directory
  }

  return $false
}

function Read-GitPromptStatus {
  param (
    [Parameter(Mandatory)]
    [string] $Path
  )

  $previousExitCode = $global:LASTEXITCODE
  $PSNativeCommandUseErrorActionPreference = $false
  $ErrorActionPreference = 'SilentlyContinue'

  try {
    $lines = & $script:GitExecutable -C $Path --no-optional-locks status --porcelain=v2 --branch --ahead-behind --untracked-files=normal 2>$null
    $gitExitCode = $global:LASTEXITCODE
  } finally {
    $global:LASTEXITCODE = $previousExitCode
  }

  if ($gitExitCode -ne 0) {
    return $null
  }

  $branch = $null
  $commit = $null
  $ahead = 0L
  $behind = 0L
  $staged = 0
  $unstaged = 0
  $untracked = 0
  $conflicts = 0

  foreach ($line in $lines) {
    switch -Regex ($line) {
      '^# branch\.head (.+)$' { $branch = $Matches[1] }
      '^# branch\.oid ([0-9a-f]{7})' { $commit = $Matches[1] }
      '^# branch\.ab \+(\d+) -(\d+)$' {
        $ahead = [long]$Matches[1]
        $behind = [long]$Matches[2]
      }
      '^[12] ([^ ])([^ ]) ' {
        if ($Matches[1] -ne '.') { $staged++ }
        if ($Matches[2] -ne '.') { $unstaged++ }
      }
      '^\? ' { $untracked++ }
      '^u ' { $conflicts++ }
    }
  }

  $isDetached = $branch -eq '(detached)'

  [pscustomobject]@{
    Branch     = if ($isDetached) { "@$commit" } else { $branch }
    IsDetached = $isDetached
    Ahead      = $ahead
    Behind     = $behind
    Staged     = $staged
    Unstaged   = $unstaged
    Untracked  = $untracked
    Conflicts  = $conflicts
  }
}

function Format-GitPromptSegment {
  param (
    [Parameter(Mandatory)]
    [pscustomobject] $Status,
    [bool] $Color
  )

  $dim = $cyan = $green = $yellow = $magenta = $red = $reset = ''
  if ($Color) {
    $esc = [char]27
    $dim = "$esc[2m"
    $cyan = "$esc[36m"
    $green = "$esc[32m"
    $yellow = "$esc[33m"
    $magenta = "$esc[35m"
    $red = "$esc[31m"
    $reset = "$esc[0m"
  }

  $branchColor = if ($Status.IsDetached) { $yellow } else { $cyan }
  $parts = [System.Collections.Generic.List[string]]::new()
  $parts.Add("$branchColor$($Status.Branch)$reset")

  if ($Status.Conflicts -gt 0) { $parts.Add("${red}!$($Status.Conflicts)$reset") }
  if ($Status.Staged -gt 0) { $parts.Add("${green}+$($Status.Staged)$reset") }
  if ($Status.Unstaged -gt 0) { $parts.Add("${yellow}~$($Status.Unstaged)$reset") }
  if ($Status.Untracked -gt 0) { $parts.Add("${magenta}?$($Status.Untracked)$reset") }

  $divergence = ''
  if ($Status.Ahead -gt 0) { $divergence += "${green}$([char]0x2191)$($Status.Ahead)$reset" }
  if ($Status.Behind -gt 0) { $divergence += "${red}$([char]0x2193)$($Status.Behind)$reset" }
  if ($divergence) {
    $parts.Add($divergence)
  }

  " ${dim}[${reset}$($parts -join ' ')${dim}]${reset}"
}

function Get-GitPromptSegment {
  param (
    [System.Management.Automation.PathInfo] $Location = (Get-Location),
    [switch] $Color = $Host.UI.SupportsVirtualTerminal
  )

  if ($Location.Provider.Name -ne 'FileSystem' -or -not $script:GitExecutable) {
    return
  }

  if (-not (Test-InGitWorkTree -Path $Location.ProviderPath)) {
    return
  }

  $status = Read-GitPromptStatus -Path $Location.ProviderPath
  if (-not $status) {
    return
  }

  Format-GitPromptSegment -Status $status -Color ([bool]$Color)
}
