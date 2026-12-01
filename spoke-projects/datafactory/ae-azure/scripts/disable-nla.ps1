$ts = Get-CimInstance -Namespace root/cimv2/terminalservices -ClassName Win32_TSGeneralSetting -Filter "TerminalName='RDP-tcp'"
if ($ts.UserAuthenticationRequired) {
    Invoke-CimMethod -InputObject $ts -MethodName SetUserAuthenticationRequired -Arguments @{ UserAuthenticationRequired = 0 } | Out-Null
}
$check = Get-CimInstance -Namespace root/cimv2/terminalservices -ClassName Win32_TSGeneralSetting -Filter "TerminalName='RDP-tcp'"
if ($check.UserAuthenticationRequired) {
    throw "NLA is still required"
}
Write-Output "UserAuthenticationRequired=$($check.UserAuthenticationRequired) SecurityLayer=$($check.SecurityLayer)"
