# Requires PowerShell 7.
[Console]::InputEncoding = [Console]::OutputEncoding =
    [System.Text.UTF8Encoding]::new()
$OutputEncoding = [Console]::OutputEncoding

function Test-Cmd {
    param([string]$Name)
    [bool](Get-Command $Name -ErrorAction Ignore)
}

function Get-ProfileInitScript {
    param([string]$Exe, [string[]]$Arguments)

    $previousExitCode = $global:LASTEXITCODE

    try {
        $output = & $Exe @Arguments | Out-String

        if ($LASTEXITCODE -ne 0) {
            throw "$Exe initialization failed (exit code $LASTEXITCODE)."
        }

        if ([string]::IsNullOrWhiteSpace($output)) {
            throw "$Exe initialization returned an empty script."
        }

        $tokens = $null
        $parseErrors = $null
        [void][System.Management.Automation.Language.Parser]::ParseInput(
            $output, [ref]$tokens, [ref]$parseErrors
        )

        if ($parseErrors.Count -gt 0) {
            throw "Invalid $Exe initialization: $($parseErrors[0].Message)"
        }

        $output
    }
    finally {
        $global:LASTEXITCODE = $previousExitCode
    }
}

# Keep generated caches outside synced configuration files.
if ($IsWindows) {
    $script:ProfileCacheDirectory = Join-Path (
        [Environment]::GetFolderPath('LocalApplicationData')
    ) 'PowerShell/pwsh-init'
}
elseif ($IsMacOS) {
    $script:ProfileCacheDirectory = Join-Path $HOME 'Library/Caches/pwsh-init'
}
else {
    $cacheRoot = if ([string]::IsNullOrWhiteSpace($env:XDG_CACHE_HOME)) {
        Join-Path $HOME '.cache'
    }
    else {
        $env:XDG_CACHE_HOME
    }

    $script:ProfileCacheDirectory = Join-Path $cacheRoot 'pwsh-init'
}

# Cache CLI completions, not session-dependent prompt initialization.
function Get-ProfileCompletionCache {
    param([string]$Exe, [string[]]$Arguments)

    $command = Get-Command $Exe -CommandType Application -ErrorAction Ignore |
        Select-Object -First 1

    if (-not $command) { return }

    $directory = $script:ProfileCacheDirectory
    $cache = Join-Path $directory "$Exe-completion-v3.ps1"
    $metadata = "$cache.metadata"

    $timestamp = (
        Get-Item -LiteralPath $command.Source -ErrorAction Stop
    ).LastWriteTimeUtc.Ticks

    $signature = "$($command.Source)|$timestamp|$($Arguments -join '|')"

    $valid = (Test-Path -LiteralPath $cache -PathType Leaf) -and
        (Test-Path -LiteralPath $metadata -PathType Leaf) -and
        ((Get-Content -LiteralPath $metadata -Raw -ErrorAction Stop) -eq $signature)

    if (-not $valid) {
        $output = Get-ProfileInitScript -Exe $command.Source -Arguments $Arguments

        New-Item -ItemType Directory -Path $directory -Force -ErrorAction Stop |
            Out-Null

        $temporary = "$cache.$([guid]::NewGuid().ToString('N')).tmp"

        try {
            Set-Content -LiteralPath $temporary -Value $output `
                -Encoding utf8 -NoNewline -ErrorAction Stop

            [System.IO.File]::Move($temporary, $cache, $true)

            Set-Content -LiteralPath $metadata -Value $signature `
                -Encoding utf8 -NoNewline -ErrorAction Stop
        }
        finally {
            if (Test-Path -LiteralPath $temporary) {
                Remove-Item -LiteralPath $temporary -ErrorAction Stop
            }
        }
    }

    $cache
}

# Editor and search defaults.
if (Test-Cmd nvim) {
    $env:EDITOR = 'nvim'
    $env:VISUAL = 'nvim'
    Set-Alias vim nvim
}

$rgConfig = Join-Path $HOME 'ripgreprc'
if (Test-Path -LiteralPath $rgConfig -PathType Leaf) {
    $env:RIPGREP_CONFIG_PATH = $rgConfig
}

# Remove solid backgrounds from directory names.
if ($PSVersionTable.PSVersion -ge [version]'7.2') {
    $PSStyle.FileInfo.Directory = "`e[38;2;137;180;250m"
}

$interactiveConsole = $Host.Name -eq 'ConsoleHost' -and
    -not [Console]::IsInputRedirected -and
    -not [Console]::IsOutputRedirected

if ($interactiveConsole) {
    Import-Module PSReadLine -ErrorAction Stop

    Set-PSReadLineOption -BellStyle None -EditMode Emacs `
        -HistoryNoDuplicates -MaximumHistoryCount 10000

    $parameters = (Get-Command Set-PSReadLineOption).Parameters

    if ($parameters.ContainsKey('ShowToolTips')) {
        Set-PSReadLineOption -ShowToolTips
    }

    if ($Host.UI.SupportsVirtualTerminal) {
        if ($parameters.ContainsKey('PredictionSource')) {
            Set-PSReadLineOption -PredictionSource History
        }

        if ($parameters.ContainsKey('PredictionViewStyle')) {
            Set-PSReadLineOption -PredictionViewStyle InlineView
        }

        Set-PSReadLineOption -Colors @{
            Command   = '#eeeeee'
            Parameter = '#ff9b71'
            String    = '#8ae234'
            Number    = '#fce94f'
            Variable  = '#ad7fa8'
            Operator  = '#eeeeee'
            Keyword   = '#e95420'
            Comment   = '#88807c'
            Type      = '#8ae234'
            Member    = '#729fcf'
            Error     = '#ef2929'
            Selection = "`e[48;2;94;39;80m`e[38;2;255;255;255m"
        }
    }

    # Bash-style editing.
    Set-PSReadLineKeyHandler -Chord Ctrl+a -Function BeginningOfLine
    Set-PSReadLineKeyHandler -Chord Ctrl+e -Function EndOfLine
    Set-PSReadLineKeyHandler -Chord Ctrl+u -Function BackwardKillLine
    Set-PSReadLineKeyHandler -Chord Ctrl+k -Function KillLine
    Set-PSReadLineKeyHandler -Chord Ctrl+w -Function UnixWordRubout
    Set-PSReadLineKeyHandler -Chord Ctrl+y -Function Yank
    Set-PSReadLineKeyHandler -Chord Ctrl+n -Function NextHistory
    Set-PSReadLineKeyHandler -Chord Ctrl+p -Function PreviousHistory
    Set-PSReadLineKeyHandler -Chord Ctrl+RightArrow -Function ForwardWord
    Set-PSReadLineKeyHandler -Chord Ctrl+LeftArrow -Function BackwardWord

    # Native completion remains available if PSFzf cannot load.
    Set-PSReadLineKeyHandler -Key Tab -Function MenuComplete
    Set-PSReadLineKeyHandler -Chord Shift+Tab -Function MenuComplete

    # 1. Initialize Oh My Posh first
    $initialized = Get-Variable ProfileOmpInitialized -Scope Script -ErrorAction Ignore

    if ((Test-Cmd oh-my-posh) -and -not ($initialized -and $initialized.Value)) {
        $ompConfig = Join-Path $HOME '.oh-my-posh/spaceship.omp.json'

        if (Test-Path -LiteralPath $ompConfig -PathType Leaf) {
            try {
                Get-ProfileInitScript -Exe oh-my-posh `
                    -Arguments @('init', 'pwsh', '--config', $ompConfig) |
                    Invoke-Expression

                $script:ProfileOmpInitialized = $true
            }
            catch {
                Write-Warning "Oh My Posh initialization failed: $($_.Exception.Message)"
            }
        }
    }

    # 2. Initialize zoxide AFTER Oh My Posh using --hook pwd
    $initialized = Get-Variable ProfileZoxideInitialized -Scope Script -ErrorAction Ignore

    if ((Test-Cmd zoxide) -and -not ($initialized -and $initialized.Value)) {
        try {
            Get-ProfileInitScript -Exe zoxide `
                -Arguments @('init', 'powershell', '--hook', 'pwd') |
                Invoke-Expression

            $script:ProfileZoxideInitialized = $true
        }
        catch {
            Write-Warning "zoxide initialization failed: $($_.Exception.Message)"
        }
    }

    function Sync-TmuxPanePath {
        param([Parameter(Mandatory)][string]$WindowsPath)

        if (-not $IsWindows -or [string]::IsNullOrWhiteSpace($env:TMUX_PANE)) {
            return
        }

        $previousExitCode = $global:LASTEXITCODE
        $wslExe = Join-Path $env:SystemRoot 'System32/wsl.exe'

        try {
            $tmuxPath = & $wslExe --exec wslpath -u -- $WindowsPath
            if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($tmuxPath)) {
                & $wslExe --exec tmux set-option -p -u -t $env:TMUX_PANE '@pwsh_wsl_path'
                if ($LASTEXITCODE -ne 0) {
                    Write-Warning 'Unable to clear the stale tmux pane path; new windows may use the previous directory.'
                }
                Write-Warning "Unable to convert the current directory for tmux: $WindowsPath"
                return
            }

            $tmuxPath = $tmuxPath.Trim()
            & $wslExe --exec tmux set-option -p -t $env:TMUX_PANE '@pwsh_wsl_path' $tmuxPath
            if ($LASTEXITCODE -ne 0) {
                & $wslExe --exec tmux set-option -p -u -t $env:TMUX_PANE '@pwsh_wsl_path'
                if ($LASTEXITCODE -ne 0) {
                    Write-Warning 'Unable to clear the stale tmux pane path; new windows may use the previous directory.'
                }
                Write-Warning "Unable to update tmux's current pane path to: $tmuxPath"
            }
        }
        finally {
            $global:LASTEXITCODE = $previousExitCode
        }
    }

    # Keep tmux's pane path current across the Windows PowerShell/WSL boundary.
    $ExecutionContext.InvokeCommand.LocationChangedAction = {
        param($source, $eventArgs)
        if ($eventArgs.NewPath -and $eventArgs.NewPath.Provider.Name -eq 'FileSystem') {
            [Environment]::CurrentDirectory = $eventArgs.NewPath.ProviderPath
            Sync-TmuxPanePath -WindowsPath $eventArgs.NewPath.ProviderPath
        }
    }

    $currentLocation = Get-Location
    if ($currentLocation.Provider.Name -eq 'FileSystem') {
        Sync-TmuxPanePath -WindowsPath $currentLocation.ProviderPath
    }

    # FZF & PSFzf configuration (using --tmux for zi to prevent 40% empty space artifacts)
    if (Test-Cmd fzf) {
        $env:FZF_DEFAULT_OPTS = @(
            '--height=100%'
            '--no-height'
            '--layout=reverse'
            '--border=rounded'
            '--info=inline'
            '--ansi'
            '--cycle'
            '--bind=ctrl-d:half-page-down,ctrl-u:half-page-up'
            '--color=bg:-1,fg:#eeeeee,bg+:#5e2750,fg+:#ffffff,hl:#e95420,hl+:#ff9b71,pointer:#e95420,marker:#e95420,prompt:#e95420,info:#aea79f,header:#aea79f,border:#77216f'
        ) -join ' '

        $env:_PSFZF_FZF_DEFAULT_OPTS = $env:FZF_DEFAULT_OPTS

        $env:FZF_CTRL_T_OPTS = @(
            '--scheme=path'
            '--prompt="Files > "'
            '--header="Tab: select | Enter: insert | Esc: cancel"'
        ) -join ' '

        $env:FZF_ALT_C_OPTS = @(
            '--scheme=path'
            '--no-multi'
            '--prompt="Directory > "'
            '--header="Enter: change directory | Esc: cancel"'
        ) -join ' '

        $env:FZF_CTRL_R_OPTS = @(
            '--no-multi'
            '--prompt="History > "'
            '--header="Enter: insert command | Esc: cancel"'
        ) -join ' '

        $fdCommand = Get-Command fd -CommandType Application `
            -ErrorAction Ignore | Select-Object -First 1

        if (-not $fdCommand) {
            $fdCommand = Get-Command fdfind -CommandType Application `
                -ErrorAction Ignore | Select-Object -First 1
        }

        if ($fdCommand) {
            $excludeOptions = @(
                '.git', '.cache', 'node_modules', '.venv', 'venv'
                '__pycache__', 'AppData', '*RECYCLE.BIN'
                '*.vdi', '*.vhd', '*.vhdx'
            ) | ForEach-Object { '--exclude "{0}"' -f $_ }

            $fdOptions = @(
                '--hidden'
                '--color=never'
                $excludeOptions
            ) -join ' '

            $env:FZF_DEFAULT_COMMAND = "$($fdCommand.Name) --type f $fdOptions"
            $env:FZF_CTRL_T_COMMAND = $env:FZF_DEFAULT_COMMAND
            $env:FZF_ALT_C_COMMAND = "$($fdCommand.Name) --type d $fdOptions"
        }
        else {
            Write-Warning 'Install fd (fd-find on Ubuntu) for faster, filtered file selection.'
        }

        $batCommand = Get-Command bat -CommandType Application `
            -ErrorAction Ignore | Select-Object -First 1

        if (-not $batCommand) {
            $batCommand = Get-Command batcat -CommandType Application `
                -ErrorAction Ignore | Select-Object -First 1
        }

        if ($batCommand) {
            $env:FZF_CTRL_T_OPTS += @(
                ' --preview="'
                $batCommand.Name
                ' --color=always --style=numbers --paging=never --line-range=:300 -- {}"'
                ' --preview-window="right,50%,wrap,hidden"'
                ' --bind=ctrl-o:toggle-preview'
                ' --header="Tab: select | Enter: insert | Ctrl+o: preview | Esc: cancel"'
            ) -join ''
        }

        try {
            Import-Module PSFzf -Global -ErrorAction Stop

            Set-PsFzfOption `
                -PSReadlineChordProvider 'Ctrl+t' `
                -PSReadlineChordReverseHistory 'Ctrl+r' `
                -PSReadlineChordSetLocation 'Alt+c' `
                -ErrorAction Stop

            $fzfParameters = (Get-Command Set-PsFzfOption).Parameters

            if ($fzfParameters.ContainsKey('TabCompletionPreviewWindow')) {
                Set-PsFzfOption `
                    -TabCompletionPreviewWindow 'hidden|right|down|hidden'
            }

            Set-PSReadLineKeyHandler -Key Tab -ScriptBlock {
                Invoke-FzfTabCompletion
            }

            Set-PSReadLineKeyHandler -Chord Ctrl+f -ScriptBlock {
                Invoke-FzfTabCompletion
            }
        }
        catch {
            Write-Warning "PSFzf initialization failed: $($_.Exception.Message)"
        }
    }

    # F4 works independently of terminal-specific Alt handling.
    Set-PSReadLineKeyHandler -Chord 'Alt+g', 'Escape,g', 'F4' `
        -BriefDescription 'SelectGitBranch' `
        -LongDescription 'Select and insert a local Git branch' `
        -ScriptBlock {
            $previousExitCode = $global:LASTEXITCODE

            try {
                if (-not (Test-Cmd git) -or -not (Test-Cmd fzf)) {
                    return
                }

                git rev-parse --git-dir 2>$null | Out-Null
                if ($LASTEXITCODE -ne 0) { return }

                $branches = @(git branch --format='%(refname:short)' 2>&1)

                if ($LASTEXITCODE -ne 0) {
                    Write-Warning "Unable to list branches: $($branches -join "`n")"
                    return
                }

                if ($branches.Count -eq 0) {
                    Write-Warning 'This repository has no local branches.'
                    return
                }

                $branch = $branches | fzf `
                    --height=40% `
                    --layout=reverse `
                    --no-multi `
                    --no-preview `
                    --prompt='Branch > ' `
                    --header='Enter: insert branch | Esc: cancel'

                $selectionExitCode = $LASTEXITCODE

                if ($selectionExitCode -in 1, 130) { return }

                if ($selectionExitCode -ne 0) {
                    Write-Warning "fzf failed (exit code $selectionExitCode)."
                    return
                }

                if (-not [string]::IsNullOrWhiteSpace($branch)) {
                    $quotedBranch = "'" + $branch.Trim().Replace("'", "''") + "'"
                    [Microsoft.PowerShell.PSConsoleReadLine]::Insert($quotedBranch)
                }
            }
            finally {
                $global:LASTEXITCODE = $previousExitCode
            }
        }

    foreach ($tool in 'gh', 'docker') {
        $arguments = if ($tool -eq 'gh') {
            @('completion', '-s', 'powershell')
        }
        else {
            @('completion', 'powershell')
        }

        try {
            $completionCache = Get-ProfileCompletionCache `
                -Exe $tool -Arguments $arguments

            if ($completionCache) {
                . $completionCache
            }
        }
        catch {
            Write-Warning "$tool completion initialization failed: $($_.Exception.Message)"
        }
    }

    if (Test-Cmd dotnet) {
        Register-ArgumentCompleter -Native -CommandName dotnet -ScriptBlock {
            param($wordToComplete, $commandAst, $cursorPosition)

            dotnet complete --position $cursorPosition $commandAst.ToString() |
                Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
                ForEach-Object {
                    [System.Management.Automation.CompletionResult]::new(
                        $_, $_, 'ParameterValue', $_
                    )
                }
        }
    }

    if (Test-Cmd winget) {
        Register-ArgumentCompleter -Native -CommandName winget -ScriptBlock {
            param($wordToComplete, $commandAst, $cursorPosition)

            winget complete --word="$wordToComplete" `
                --commandline $commandAst.ToString() --position $cursorPosition |
                Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
                ForEach-Object {
                    [System.Management.Automation.CompletionResult]::new(
                        $_, $_, 'ParameterValue', $_
                    )
                }
        }
    }
}

# Use Get-ChildItem when you need PowerShell file objects.
if (Test-Cmd eza) {
    if (Test-Path Alias:ls) {
        Remove-Item Alias:ls -Force -ErrorAction Stop
    }

    function ls {
        eza --group-directories-first --icons --color=auto @args
    }

    function l {
        eza --group-directories-first --icons --color=auto @args
    }

    function ll {
        eza --long --all --group-directories-first --header --git `
            --icons --color=auto --time-style=long-iso @args
    }
}

if ($IsWindows) {
    function wsl {
        $originalPath = $env:Path

        try {
            $env:Path = ($originalPath -split ';' |
                Where-Object {
                    $_.TrimEnd('\') -ine '{{PATH_DROP}}'
                }) -join ';'

            if ($MyInvocation.ExpectingInput) {
                $input | & "$env:SystemRoot\System32\wsl.exe" @args
            }
            else {
                & "$env:SystemRoot\System32\wsl.exe" @args
            }
        }
        finally {
            $env:Path = $originalPath
        }
    }

    Set-Alias open explorer.exe
}

# Remove aliases that would hide the Git helpers.
foreach ($name in 'gcb', 'gcm', 'gps') {
    if (Test-Path "Alias:$name") {
        Remove-Item "Alias:$name" -Force -ErrorAction Stop
    }
}

function Set-GitRoot {
    $root = git rev-parse --show-toplevel
    if ($LASTEXITCODE -ne 0) { return }

    Set-Location -LiteralPath $root -ErrorAction Stop
}
Set-Alias cdg Set-GitRoot

function gs   { git status -sb @args }

function ga   { git add @args }
function gaa  { git add --all @args }
function gd   { git diff @args }
function gds  { git diff --staged @args }
function gll  { git log @args }
function glo  { git log --oneline --graph --decorate @args }
function gb   { git branch @args }
function gba  { git branch -a @args }
function gco  { git checkout @args }
function gcb  { git checkout -b @args }
function gbd  { git branch -d @args }

# Quote the complete message: gcm "Fix login issue" --amend
function gcm {
    param([string]$Message)

    if ([string]::IsNullOrWhiteSpace($Message)) {
        Write-Error 'Provide a quoted commit message: gcm "Fix issue".'
        return
    }

    git commit -m $Message @args
}

function gca  { git commit -a @args }
function gpl  { git pull @args }
function gps  { git push @args }
function grbc { git rebase --continue @args }
function grba { git rebase --abort @args }

function touch {
    param([Parameter(Mandatory, Position = 0)][string[]]$Path)

    foreach ($file in $Path) {
        if (Test-Path -LiteralPath $file -PathType Leaf) {
            (Get-Item -LiteralPath $file -ErrorAction Stop).LastWriteTime = Get-Date
        }
        elseif (Test-Path -LiteralPath $file) {
            Write-Error "Not a file: $file"
        }
        else {
            New-Item -ItemType File -Path $file -ErrorAction Stop | Out-Null
        }
    }
}

# Search file contents with ripgrep.
if (Test-Cmd rg) {
    Set-Alias rgrep rg
}

# Find commands and their locations.
Set-Alias which Get-Command

# Display files without line numbers, borders, or paging.
if (Test-Cmd bat) {
    if (Test-Path Alias:cat) {
        Remove-Item Alias:cat -Force -ErrorAction Stop
    }

    function cat {
        bat --style=plain --paging=never @args
    }
}