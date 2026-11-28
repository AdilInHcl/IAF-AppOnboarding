Function Get-Allianz_ALPSPreprod_14c {
    <#
        .SYNOPSIS
            Get the current version and download URL for Allianz ALPS Preprod 14c.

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
