# =============================================================================
# PowerShell Profile Configuration
# Requires PowerShell 7+
# =============================================================================

[Console]::InputEncoding = [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new()
$OutputEncoding = [Console]::OutputEncoding

# =============================================================================
# Ensure WindowsApps commands are available in WSL/tmux-launched PowerShell
# =============================================================================
$windowsApps = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps'
if ($env:Path -split ';' -notcontains $windowsApps) {
    $env:Path += ";$windowsApps"
}

# =============================================================================
# Core Utility Functions
# =============================================================================

<#
.SYNOPSIS
    Tests whether a command exists in the current environment.
.PARAMETER Name
    The name of the command or executable.
#>
function Test-Cmd {
    param([string]$Name)
    [bool](Get-Command $Name -ErrorAction Ignore)
}

<#
.SYNOPSIS
    Safely executes and validates an external command's initialization script.
.PARAMETER Exe
    Path or name of the executable.
.PARAMETER Arguments
    Arguments passed to the executable to generate the script.
#>
function Get-ProfileInitScript {
    param(
        [string]$Exe,
        [string[]]$Arguments
    )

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

# =============================================================================
# Profile Cache Directory Setup
# Keep generated caches outside synced configuration files.
# =============================================================================
if ($IsWindows) {
    $script:ProfileCacheDirectory = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'PowerShell/pwsh-init'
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

<#
.SYNOPSIS
    Caches CLI completion scripts to optimize startup speed.
.PARAMETER Exe
    The executable name.
.PARAMETER Arguments
    Arguments needed to generate completion scripts.
.PARAMETER Name
    Cache file name (without extension).
.PARAMETER DependsOn
    Extra files whose timestamps invalidate the cache (e.g. a config file).
.PARAMETER Transform
    Rewrites the generated script before it is cached.
#>
function Get-ProfileCompletionCache {
    param(
        [string]$Exe,
        [string[]]$Arguments,
        [string]$Name = "$Exe-completion-v3",
        [string[]]$DependsOn = @(),
        [scriptblock]$Transform
    )

    $command = Get-Command $Exe -CommandType Application -ErrorAction Ignore | Select-Object -First 1
    if (-not $command) { return }

    $directory = $script:ProfileCacheDirectory
    $cache = Join-Path $directory "$Name.ps1"
    $metadata = "$cache.metadata"

    $timestamp = (Get-Item -LiteralPath $command.Source -ErrorAction Stop).LastWriteTimeUtc.Ticks
    $signature = "$($command.Source)|$timestamp|$($Arguments -join '|')"
    foreach ($dependency in $DependsOn) {
        $signature += "|$dependency|$((Get-Item -LiteralPath $dependency -ErrorAction Stop).LastWriteTimeUtc.Ticks)"
    }

    $valid = (Test-Path -LiteralPath $cache -PathType Leaf) -and
    (Test-Path -LiteralPath $metadata -PathType Leaf) -and
    ((Get-Content -LiteralPath $metadata -Raw -ErrorAction Stop) -eq $signature)

    if (-not $valid) {
        $output = Get-ProfileInitScript -Exe $command.Source -Arguments $Arguments
        if ($Transform) {
            $output = & $Transform $output
        }

        New-Item -ItemType Directory -Path $directory -Force -ErrorAction Stop | Out-Null

        $temporary = "$cache.$([guid]::NewGuid().ToString('N')).tmp"

        try {
            Set-Content -LiteralPath $temporary -Value $output -Encoding utf8 -NoNewline -ErrorAction Stop
            [System.IO.File]::Move($temporary, $cache, $true)
            Set-Content -LiteralPath $metadata -Value $signature -Encoding utf8 -NoNewline -ErrorAction Stop
        }
        finally {
            if (Test-Path -LiteralPath $temporary) {
                Remove-Item -LiteralPath $temporary -ErrorAction Stop
            }
        }
    }

    $cache
}

# =============================================================================
# Environment & Editor Defaults
# =============================================================================
if (Test-Cmd nvim) {
    $env:EDITOR = 'nvim'
    $env:VISUAL = 'nvim'
    Set-Alias vim nvim
}

$rgConfig = Join-Path $HOME 'ripgreprc'
if (Test-Path -LiteralPath $rgConfig -PathType Leaf) {
    $env:RIPGREP_CONFIG_PATH = $rgConfig
}

# Remove solid backgrounds from directory names in PS 7.2+
if ($PSVersionTable.PSVersion -ge [version]'7.2') {
    $PSStyle.FileInfo.Directory = "`e[38;2;137;180;250m"
}

# =============================================================================
# Interactive Console Configuration (PSReadLine, Prompts, FZF)
# =============================================================================
$interactiveConsole = ($Host.Name -eq 'ConsoleHost' -and
    -not [Console]::IsInputRedirected -and
    -not [Console]::IsOutputRedirected) -or
    $Host.Name -eq 'Visual Studio Code Host'

if ($interactiveConsole) {
    $psReadLineAvailable = $null -ne (Get-Command Set-PSReadLineOption -ErrorAction Ignore)

    if (-not $psReadLineAvailable -and $Host.Name -ne 'Visual Studio Code Host') {
        try {
            Import-Module PSReadLine -ErrorAction Stop
            $psReadLineAvailable = $null -ne (Get-Command Set-PSReadLineOption -ErrorAction Ignore)
        }
        catch {
            Write-Warning "PSReadLine initialization was skipped: $($_.Exception.Message)"
        }
    }

    if ($psReadLineAvailable) {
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

        # Catppuccin Mocha, matching Alacritty and Zellij.
        # InlinePrediction is a fixed truecolor: the default relies on SGR dim, which renders too faint a difference here.
        Set-PSReadLineOption -Colors @{
            Command          = '#89b4fa'  # blue
            Default          = '#cdd6f4'  # text
            Parameter        = '#fab387'  # peach
            String           = '#a6e3a1'  # green
            Number           = '#fab387'  # peach
            Variable         = '#cba6f7'  # mauve
            Operator         = '#89dceb'  # sky
            Keyword          = '#f38ba8'  # red
            Type             = '#f9e2af'  # yellow
            Member           = '#94e2d5'  # teal
            Comment          = '#7f849c'  # overlay1
            Error            = '#f38ba8'  # red
            InlinePrediction = "`e[38;2;108;112;134;3m"                 # overlay0, italic
            Selection        = "`e[48;2;69;71;90m`e[38;2;205;214;244m"  # surface1 bg, text fg
        }
    }

    # Bash-style line editing key handlers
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

    Set-PSReadLineKeyHandler -Key Tab -Function MenuComplete
    Set-PSReadLineKeyHandler -Chord Shift+Tab -Function MenuComplete

    # 1. Initialize Oh My Posh prompt theme engine
    $initialized = Get-Variable ProfileOmpInitialized -Scope Script -ErrorAction Ignore

    if ((Test-Cmd oh-my-posh) -and -not ($initialized -and $initialized.Value)) {
        $ompConfig = Join-Path $HOME '.oh-my-posh/spaceship.omp.json'

        if (Test-Path -LiteralPath $ompConfig -PathType Leaf) {
            try {
                # The init script only differs per run by POSH_SESSION_ID, so cache it and mint a new ID on load.
                $ompCache = Get-ProfileCompletionCache -Exe oh-my-posh -Name 'oh-my-posh-init-v1' `
                    -Arguments @('init', 'pwsh', '--config', $ompConfig, '--print', '--eval') `
                    -DependsOn @((Get-Item -LiteralPath $ompConfig).ResolvedTarget) `
                    -Transform {
                    param($script)
                    $pattern = '\$env:POSH_SESSION_ID = "[0-9a-fA-F-]+";'
                    if ($script -notmatch $pattern) {
                        throw 'Unexpected oh-my-posh init script: POSH_SESSION_ID assignment not found.'
                    }
                    ([regex]$pattern).Replace($script, { '$env:POSH_SESSION_ID = [guid]::NewGuid().ToString();' }, 1)
                }
                . $ompCache

                $script:ProfileOmpInitialized = $true
            }
            catch {
                Write-Warning "Oh My Posh initialization failed: $($_.Exception.Message)"
            }
        }
    }

    # 2. Initialize zoxide directory jumper (hooked to pwd)
    $initialized = Get-Variable ProfileZoxideInitialized -Scope Script -ErrorAction Ignore

    if ((Test-Cmd zoxide) -and -not ($initialized -and $initialized.Value)) {
        try {
            $zoxideCache = Get-ProfileCompletionCache -Exe zoxide -Name 'zoxide-init-v1' `
                -Arguments @('init', 'powershell', '--hook', 'pwd')
            . $zoxideCache

            $script:ProfileZoxideInitialized = $true
        }
        catch {
            Write-Warning "zoxide initialization failed: $($_.Exception.Message)"
        }
    }

    <#
    .SYNOPSIS
        Syncs the current Windows working directory to WSL Tmux panes if applicable.
    .PARAMETER WindowsPath
        The absolute path on the Windows file system.
    #>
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
                    Write-Warning 'Unable to clear the stale tmux pane path.'
                }
                Write-Warning "Unable to convert path for tmux: $WindowsPath"
                return
            }

            $tmuxPath = $tmuxPath.Trim()
            & $wslExe --exec tmux set-option -p -t $env:TMUX_PANE '@pwsh_wsl_path' $tmuxPath
            if ($LASTEXITCODE -ne 0) {
                & $wslExe --exec tmux set-option -p -u -t $env:TMUX_PANE '@pwsh_wsl_path'
                if ($LASTEXITCODE -ne 0) {
                    Write-Warning 'Unable to clear the stale tmux pane path.'
                }
                Write-Warning "Unable to update tmux pane path to: $tmuxPath"
            }
        }
        finally {
            $global:LASTEXITCODE = $previousExitCode
        }
    }

    # Automatically update Tmux pane path on location changes
    $ExecutionContext.InvokeCommand.LocationChangedAction = {
        param($source, $eventArgs)
        if ($eventArgs.NewPath -and $eventArgs.NewPath.Provider.Name -eq 'FileSystem') {
            [Environment]::CurrentDirectory = $eventArgs.NewPath.ProviderPath
            Sync-TmuxPanePath -WindowsPath $eventArgs.NewPath.ProviderPath
        }
    }

    # No sync at startup: tmux-pwsh launches pwsh in the pane's own path, so an unset
    # @pwsh_wsl_path already falls back to the correct #{pane_current_path}.

    # =========================================================================
    # FZF & PSFzf Interactive Selection Configuration
    # =========================================================================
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

        # Locate optimal `fd` command tool
        $fdCommand = Get-Command fd -CommandType Application -ErrorAction Ignore | Select-Object -First 1
        if (-not $fdCommand) {
            $fdCommand = Get-Command fdfind -CommandType Application -ErrorAction Ignore | Select-Object -First 1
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
            Write-Warning 'Install fd (fd-find on Ubuntu) for optimized file filtering.'
        }

        # Locate `bat` previewer tool
        $batCommand = Get-Command bat -CommandType Application -ErrorAction Ignore | Select-Object -First 1
        if (-not $batCommand) {
            $batCommand = Get-Command batcat -CommandType Application -ErrorAction Ignore | Select-Object -First 1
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

        <#
        .SYNOPSIS
            Imports and configures PSFzf on first use (importing it costs ~300 ms at startup).
        #>
        function global:Initialize-ProfilePsFzf {
            if (Get-Module PSFzf) { return $true }

            try {
                Import-Module PSFzf -Global -ErrorAction Stop

                Set-PsFzfOption `
                    -PSReadlineChordProvider 'Ctrl+t' `
                    -PSReadlineChordReverseHistory 'Ctrl+r' `
                    -PSReadlineChordSetLocation 'Alt+c' `
                    -ErrorAction Stop

                $fzfParameters = (Get-Command Set-PsFzfOption).Parameters

                if ($fzfParameters.ContainsKey('TabCompletionPreviewWindow')) {
                    Set-PsFzfOption -TabCompletionPreviewWindow 'hidden|right|down|hidden'
                }

                Set-PSReadLineKeyHandler -Key Tab -ScriptBlock { Invoke-FzfTabCompletion }
                Set-PSReadLineKeyHandler -Chord Ctrl+f -ScriptBlock { Invoke-FzfTabCompletion }
                $true
            }
            catch {
                Write-Warning "PSFzf initialization failed: $($_.Exception.Message)"
                $false
            }
        }

        # Placeholder handlers: load PSFzf (which rebinds these chords), then run the requested action.
        Set-PSReadLineKeyHandler -Chord Ctrl+t -ScriptBlock {
            if (Initialize-ProfilePsFzf) { Invoke-FzfPsReadlineHandlerProvider }
        }
        Set-PSReadLineKeyHandler -Chord Ctrl+r -ScriptBlock {
            if (Initialize-ProfilePsFzf) { Invoke-FzfPsReadlineHandlerHistory }
        }
        Set-PSReadLineKeyHandler -Chord Alt+c -ScriptBlock {
            if (Initialize-ProfilePsFzf) { Invoke-FzfPsReadlineHandlerSetLocation }
        }
        Set-PSReadLineKeyHandler -Chord Tab, Ctrl+f -ScriptBlock {
            if (Initialize-ProfilePsFzf) { Invoke-FzfTabCompletion }
            else { [Microsoft.PowerShell.PSConsoleReadLine]::MenuComplete() }
        }
    }

    <#
    .SYNOPSIS
        Fuzzy find, select, and switch/attach to an existing Tmux session.
    #>
    function fs {
        param()
        $previousExitCode = $global:LASTEXITCODE

        try {
            if (-not (Test-Cmd fzf)) {
                Write-Warning "fzf is required for the session picker."
                return
            }

            $useWslTmux = $false
            $tmuxCmd = Get-Command tmux -ErrorAction Ignore
            if (-not $tmuxCmd -and $IsWindows -and (Test-Path "$env:SystemRoot\System32\wsl.exe")) {
                $useWslTmux = $true
            }
            elseif (-not $tmuxCmd) {
                Write-Warning "tmux is not installed or available in PATH."
                return
            }

            $sessions = if ($useWslTmux) {
                & "$env:SystemRoot\System32\wsl.exe" --exec tmux list-sessions -F "#{session_name}" 2>$null
            }
            else {
                tmux list-sessions -F "#{session_name}" 2>$null
            }

            if ($LASTEXITCODE -ne 0 -or -not $sessions) {
                Write-Warning "No active tmux sessions found."
                return
            }

            $selectedSession = $sessions | fzf `
                --height=40% `
                --layout=reverse `
                --no-multi `
                --prompt="Tmux Session > " `
                --header="Enter: attach/switch | Esc: cancel"

            if ($LASTEXITCODE -in 1, 130 -or [string]::IsNullOrWhiteSpace($selectedSession)) {
                return
            }

            $sessionName = $selectedSession.Trim()

            if ($env:TMUX) {
                if ($useWslTmux) {
                    & "$env:SystemRoot\System32\wsl.exe" --exec tmux switch-client -t "$sessionName"
                }
                else {
                    tmux switch-client -t "$sessionName"
                }
            }
            else {
                if ($useWslTmux) {
                    & "$env:SystemRoot\System32\wsl.exe" --exec tmux attach-session -t "$sessionName"
                }
                else {
                    tmux attach-session -t "$sessionName"
                }
            }
        }
        finally {
            $global:LASTEXITCODE = $previousExitCode
        }
    }

    # Bind F4 / Alt+g for interactive local Git branch selection
    Set-PSReadLineKeyHandler -Chord 'Alt+g', 'Escape,g', 'F4' `
        -BriefDescription 'SelectGitBranch' `
        -LongDescription 'Select and insert a local Git branch via fzf' `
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

    # Setup automated dynamic completions for external binaries.
    # docker is omitted: it only exists inside WSL, and a failed PATH lookup costs ~150 ms per pane.
    try {
        $completionCache = Get-ProfileCompletionCache -Exe gh -Arguments @('completion', '-s', 'powershell')
        if ($completionCache) {
            . $completionCache
        }
    }
    catch {
        Write-Warning "gh completion initialization failed: $($_.Exception.Message)"
    }

    if (Test-Cmd dotnet) {
        Register-ArgumentCompleter -Native -CommandName dotnet -ScriptBlock {
            param($wordToComplete, $commandAst, $cursorPosition)

            dotnet complete --position $cursorPosition $commandAst.ToString() |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
            ForEach-Object {
                [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterValue', $_)
            }
        }
    }

        if (Test-Cmd winget) {
            Register-ArgumentCompleter -Native -CommandName winget -ScriptBlock {
                param($wordToComplete, $commandAst, $cursorPosition)

                winget complete --word="$wordToComplete" --commandline $commandAst.ToString() --position $cursorPosition |
                Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
                ForEach-Object {
                    [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterValue', $_)
                }
            }
        }
    }
}

# =============================================================================
# Modern File Listing Overrides (Eza Integration)
# =============================================================================
if (Test-Cmd eza) {
    if (Test-Path Alias:ls) {
        Remove-Item Alias:ls -Force -ErrorAction Stop
    }

    function ls { eza --group-directories-first --icons --color=auto @args }
    function l { eza --group-directories-first --icons --color=auto @args }
    function ll { eza --long --all --group-directories-first --header --git --icons --color=auto --time-style=long-iso @args }
}

# =============================================================================
# Windows-Specific Utilities & Helpers
# =============================================================================
if ($IsWindows) {
    function wsl {
        $originalPath = $env:Path

        try {
            $env:Path = ($originalPath -split ';' |
                Where-Object { $_.TrimEnd('\') -ine '{{PATH_DROP}}' }) -join ';'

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

# =============================================================================
# Git Short Aliases & Workflow Helpers
# =============================================================================
foreach ($name in 'gcb', 'gcm', 'gps') {
    if (Test-Path "Alias:$name") {
        Remove-Item "Alias:$name" -Force -ErrorAction Stop
    }

    <#
.SYNOPSIS
    Navigates directly to the root directory of the current Git repository.
#>
}

function Set-GitRoot {
    $root = git rev-parse --show-toplevel
    if ($LASTEXITCODE -ne 0) { return }

    Set-Location -LiteralPath $root -ErrorAction Stop
}
Set-Alias cdg Set-GitRoot

function gs { git status -sb @args }
function ga { git add @args }
function gaa { git add --all @args }
function gd { git diff @args }
function gds { git diff --staged @args }
function gll { git log @args }
function glo { git log --oneline --graph --decorate @args }
function gb { git branch @args }
function gba { git branch -a @args }
function gco { git checkout @args }
function gcb { git checkout -b @args }
function gbd { git branch -d @args }

<#
.SYNOPSIS
    Smart Git commit wrapper enforcing a required message parameter.
#>
function gcm {
    param([string]$Message)

    if ([string]::IsNullOrWhiteSpace($Message)) {
        Write-Error 'Provide a quoted commit message: gcm "Fix issue".'
        return
    }

    git commit -m $Message @args
}

function gca { git commit -a @args }
function gpl { git pull @args }
function gps { git push @args }
function grbc { git rebase --continue @args }
function grba { git rebase --abort @args }

<#
.SYNOPSIS
    Cross-platform touch implementation to update timestamps or create empty files.
#>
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

# =============================================================================
# Search and File Viewing Shortcuts
# =============================================================================
if (Test-Cmd rg) {
    Set-Alias rgrep rg
}

Set-Alias which Get-Command

if (Test-Cmd bat) {
    if (Test-Path Alias:cat) {
        Remove-Item Alias:cat -Force -ErrorAction Stop
    }

    function cat { bat --style=plain --paging=never @args }
}