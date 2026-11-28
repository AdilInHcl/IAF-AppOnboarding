Function Get-Allianz_ParisPreprod_14c-UK {
    <#
        .SYNOPSIS
            Get the current version and download URL for Allianz_ParisPreprod14c-UK.

        .NOTES
            Site:
            Author:
    #>
    [OutputType([System.Management.Automation.PSObject])]
    [CmdletBinding(SupportsShouldProcess = $False)]
    param (
        [Parameter(Mandatory = $False, Position = 0)]
        [ValidateNotNull()]
        [System.Management.Automation.PSObject]
        $res = (Get-FunctionResource -AppName ("$($MyInvocation.MyCommand)".Split("-"))[1])
    )

    # Pass the repo releases API URL and return a formatted object
    $params = @{
        Uri          = $res.Get.Uri
        MatchVersion = $res.Get.MatchVersion
        Filter       = $res.Get.MatchFileTypes
    }
    $object = Get-AllianzGitHubRepoRelease @params
    Write-Output -InputObject $object
}
