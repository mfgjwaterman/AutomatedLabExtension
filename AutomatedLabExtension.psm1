# Load private functions.

$privateFunctions = @(
    Get-ChildItem `
        -Path "$PSScriptRoot\Private" `
        -Filter '*.ps1' `
        -Recurse `
        -File
)

foreach ($file in $privateFunctions) {
    . $file.FullName
}

# Load public functions.

$publicFunctions = @(
    Get-ChildItem `
        -Path "$PSScriptRoot\Public" `
        -Filter '*.ps1' `
        -Recurse `
        -File
)

foreach ($file in $publicFunctions) {
    . $file.FullName
}

# Export public functions.

if ($publicFunctions.Count -gt 0) {
    Export-ModuleMember -Function $publicFunctions.BaseName
}
else {
    Export-ModuleMember -Function @()
}