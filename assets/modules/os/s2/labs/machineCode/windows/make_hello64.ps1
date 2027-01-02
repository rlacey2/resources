# make_hello64.ps1
# Builds hello64.exe, a small 64-bit Windows program, from machine code.
# It only writes one file, in the current folder.

# ---------------------------------------------------------------
# 1. The text. Keep it at exactly 13 characters if you change it.
# ---------------------------------------------------------------
$text = 'Hello, World!'

# ---------------------------------------------------------------
# 2. The machine code
# ---------------------------------------------------------------
$machineCode = @(
    '48 83 EC 38'                   # sub  rsp, 56          make some working space
    'B9 F5 FF FF FF'                # mov  ecx, -11         -11 means "the screen"
    'FF 15 F1 0F 00 00'             # call GetStdHandle     ask Windows for the screen
    '48 89 C1'                      # mov  rcx, rax         where to write: the screen
    '48 8D 15 07 10 00 00'          # lea  rdx, [text]      what to write: the text
    '41 B8 0F 00 00 00'             # mov  r8d, 15          how many bytes to write
    '4C 8D 4C 24 28'                # lea  r9, [rsp+40]     a place for the result
    '48 C7 44 24 20 00 00 00 00'    # mov  [rsp+32], 0      an option that is not used
    'FF 15 D5 0F 00 00'             # call WriteFile        ask Windows to write
    '31 C9'                         # xor  ecx, ecx         exit code 0 means success
    'FF 15 D5 0F 00 00'             # call ExitProcess      ask Windows to end the program
)

if ($text.Length -ne 13) {
    Write-Host 'Please use a text with exactly 13 characters.'
    return
}

# ---------------------------------------------------------------
# 3. The wrapping. Windows needs this "PE header" to load the file.
#    You are not expected to learn this part.
# ---------------------------------------------------------------
$file = New-Object byte[] 1536      # 3 blocks of 512: header, code, data

function Put-Bytes([int]$at, [byte[]]$bytes) { [Array]::Copy($bytes, 0, $file, $at, $bytes.Length) }
function Put-Text([int]$at, [string]$s)  { Put-Bytes $at ([Text.Encoding]::ASCII.GetBytes($s)) }
function Put-16([int]$at, [int]$n)       { Put-Bytes $at ([BitConverter]::GetBytes([uint16]$n)) }
function Put-32([int]$at, [long]$n)      { Put-Bytes $at ([BitConverter]::GetBytes([uint32]$n)) }
function Put-64([int]$at, [long]$n)      { Put-Bytes $at ([BitConverter]::GetBytes([uint64]$n)) }

# The start of the file
Put-Text 0 'MZ'                     # every .exe begins with the letters MZ
Put-32 0x3C 0x40                    # where the PE header starts
Put-Text 0x40 'PE'
Put-16 0x44 0x8664                  # for a 64-bit x86 processor
Put-16 0x46 2                       # two sections: code and data
Put-16 0x54 240                     # size of the next part
Put-16 0x56 0x23                    # this is a program

# How Windows should load it
Put-16 0x58 0x20B                   # 64-bit format
Put-32 0x5C 512                     # size of the code
Put-32 0x60 512                     # size of the data
Put-32 0x68 0x1000                  # the first instruction
Put-32 0x6C 0x1000
Put-64 0x70 0x140000000             # the address where the program is loaded
Put-32 0x78 0x1000
Put-32 0x7C 512
Put-16 0x80 6                       # version numbers
Put-16 0x88 6
Put-32 0x90 0x3000                  # size in memory
Put-32 0x94 512                     # size of this header
Put-16 0x9C 3                       # a program for the command window
Put-16 0x9E 0x8100                  # data can't be run as code
Put-64 0xA0 0x100000                # memory for the stack and the heap
Put-64 0xA8 0x1000
Put-64 0xB0 0x100000
Put-64 0xB8 0x1000
Put-32 0xC4 16
Put-32 0xD0 0x2030                  # the list of Windows services that it uses
Put-32 0xD4 40
Put-32 0x128 0x2000
Put-32 0x12C 32

# The code section
Put-Text 0x148 '.text'
Put-32 0x150 512
Put-32 0x154 0x1000
Put-32 0x158 512
Put-32 0x15C 512
Put-32 0x16C 0x60000020             # may be read and run

# The data section
Put-Text 0x170 '.rdata'
Put-32 0x178 512
Put-32 0x17C 0x2000
Put-32 0x180 512
Put-32 0x184 1024
Put-32 0x194 0x40000040             # may only be read

# ---------------------------------------------------------------
# 4. Put the code, the text and the list of services into the file
# ---------------------------------------------------------------
$code = ($machineCode -join ' ').Split(' ') | ForEach-Object { [Convert]::ToByte($_, 16) }
Put-Bytes 512 $code

Put-Text 0x420 ($text + "`r`n")     # the text, then a new line

Put-32 0x430 0x2060                 # the services come from KERNEL32.dll
Put-32 0x43C 0x2080
Put-32 0x440 0x2000
Put-Text 0x480 'KERNEL32.dll'
$place = 0x90
$slot = 0
foreach ($service in 'GetStdHandle', 'WriteFile', 'ExitProcess') {
    Put-Text (0x400 + $place + 2) $service
    Put-64 (0x400 + $slot) (0x2000 + $place)
    Put-64 (0x460 + $slot) (0x2000 + $place)
    $place += 0x10
    $slot += 8
}

# ---------------------------------------------------------------
# 5. Save the program
# ---------------------------------------------------------------
$path = Join-Path (Get-Location).ProviderPath 'hello64.exe'
[IO.File]::WriteAllBytes($path, $file)
Write-Host "Made $path ($($file.Length) bytes, with $($code.Count) bytes of machine code)."
