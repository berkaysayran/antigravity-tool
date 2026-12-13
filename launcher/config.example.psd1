# Copy to config.psd1 (ignored by git) and edit. agy can read this file, so put no secrets in it.
@{
    # The project agy works in. The limited account may read it.
    ProjectDir = 'D:\code\my-project'
    # Job progress, output and notes. The limited account writes here. Keep it outside the tool folder.
    RunsDir    = 'D:\agy-runs'

    # More folders agy may read, and folders it may change.
    ReadDirs   = @()
    WriteDirs  = @('D:\code\my-project\out')

    # The limited Windows account that agy runs as.
    Account    = 'agy-limited'

    # Folders put on PATH for jobs, such as where agy.exe and your build tools are.
    ToolPaths  = @("C:\Users\you\AppData\Local\Microsoft\WinGet\Packages\Google.AntigravityCLI_Microsoft.Winget.Source_8wekyb3d8bbwe")
    # Extra environment variables for jobs.
    Environment = @{}

    Model      = 'gemini-4-neon-medium'
    MaxSteps   = 45
    MaxTokens  = 4000000

    # Add your own build command here. A running command that matches this is treated as a build: no "stalled" alert, and the step cap waits for it.
    BuildPattern = 'copy-with-progress'

    # Optional: before each job, save this repository's uncommitted changes where agy has no access.
    BackupRepo = ''
    BackupDir  = ''
}
