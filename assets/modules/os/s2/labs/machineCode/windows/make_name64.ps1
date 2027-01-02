# make_name64.ps1
# Builds name64.exe, a small 64-bit Windows program, from machine code.
# The program asks for your name, prints it, and saves it in name.txt.
# This script only writes one file, name64.exe, in the current folder.

# ---------------------------------------------------------------
# 1. The texts. The machine code knows how long they are, so keep
#    the same number of characters if you change one.
# ---------------------------------------------------------------
$question = 'What is your name? '       # 19 characters, with the space
$hello    = 'Hello, '                   #  7 characters, with the space
$saved    = 'Saved in name.txt'         # 17 characters
$filename = 'name.txt'                  # 15 characters at most

# ---------------------------------------------------------------
# 2. The machine code
# ---------------------------------------------------------------
$machineCode = @(
    # Get ready
    '48 83 EC 48'                         # sub rsp, 72              make some working space

    # Step 1: get the screen
    'B9 F5 FF FF FF'                      # mov ecx, -11             -11 means "the screen"
    'FF 15 F1 0F 00 00'                   # call GetStdHandle        ask Windows for the screen
    '48 89 C3'                            # mov rbx, rax             keep the screen handle in RBX

    # Step 2: print the question
    '48 89 D9'                            # mov rcx, rbx             where: the screen
    '48 8D 15 04 11 00 00'                # lea rdx, [question]      what: the question
    '41 B8 13 00 00 00'                   # mov r8d, 19              how many bytes
    '4C 8D 0D DF 1F 00 00'                # lea r9, [count]          a place for the result
    '48 C7 44 24 20 00 00 00 00'          # mov [rsp+32], 0          an option that is not used
    'FF 15 D8 0F 00 00'                   # call WriteFile           ask Windows to write

    # Step 3: read the name
    'B9 F6 FF FF FF'                      # mov ecx, -10             -10 means "the keyboard"
    'FF 15 BD 0F 00 00'                   # call GetStdHandle        ask Windows for the keyboard
    '48 89 C1'                            # mov rcx, rax             where from: the keyboard
    '48 8D 15 C3 1F 00 00'                # lea rdx, [name]          where to put the name
    '41 B8 64 00 00 00'                   # mov r8d, 100             read 100 bytes at most
    '4C 8D 0D A6 1F 00 00'                # lea r9, [length]         Windows puts the length here
    '48 C7 44 24 20 00 00 00 00'          # mov [rsp+32], 0          an option that is not used
    'FF 15 9F 0F 00 00'                   # call ReadFile            ask Windows to read

    # Step 4: print "Hello, "
    '48 89 D9'                            # mov rcx, rbx             where: the screen
    '48 8D 15 CD 10 00 00'                # lea rdx, [hello]         what: "Hello, "
    '41 B8 07 00 00 00'                   # mov r8d, 7               how many bytes
    '4C 8D 0D 88 1F 00 00'                # lea r9, [count]          a place for the result
    '48 C7 44 24 20 00 00 00 00'          # mov [rsp+32], 0          an option that is not used
    'FF 15 81 0F 00 00'                   # call WriteFile           ask Windows to write

    # Step 5: print the name
    '48 89 D9'                            # mov rcx, rbx             where: the screen
    '48 8D 15 77 1F 00 00'                # lea rdx, [name]          what: the name
    '44 8B 05 60 1F 00 00'                # mov r8d, [length]        how many bytes: the length from step 3
    '4C 8D 0D 61 1F 00 00'                # lea r9, [count]          a place for the result
    '48 C7 44 24 20 00 00 00 00'          # mov [rsp+32], 0          an option that is not used
    'FF 15 5A 0F 00 00'                   # call WriteFile           ask Windows to write

    # Step 6: make the file
    '48 8D 0D B3 10 00 00'                # lea rcx, [filename]      the file name: name.txt
    'BA 00 00 00 40'                      # mov edx, 0x40000000      we want to write
    '45 31 C0'                            # xor r8d, r8d             don't share the file
    '45 31 C9'                            # xor r9d, r9d             normal security
    '48 C7 44 24 20 02 00 00 00'          # mov [rsp+32], 2          make a new file, or replace the old one
    '48 C7 44 24 28 80 00 00 00'          # mov [rsp+40], 128        a normal file
    '48 C7 44 24 30 00 00 00 00'          # mov [rsp+48], 0          an option that is not used
    'FF 15 2F 0F 00 00'                   # call CreateFile          ask Windows to make the file
    '48 83 F8 FF'                         # cmp rax, -1              -1 means that it did not work
    '74 61'                               # je fail                  if so, jump to "Problem" below
    '48 89 C7'                            # mov rdi, rax             keep the file handle in RDI

    # Step 7: save the name in the file
    '48 89 F9'                            # mov rcx, rdi             where: the file
    '48 8D 15 14 1F 00 00'                # lea rdx, [name]          what: the name
    '44 8B 05 FD 1E 00 00'                # mov r8d, [length]        how many bytes
    '4C 8D 0D FE 1E 00 00'                # lea r9, [count]          a place for the result
    '48 C7 44 24 20 00 00 00 00'          # mov [rsp+32], 0          an option that is not used
    'FF 15 F7 0E 00 00'                   # call WriteFile           ask Windows to write

    # Step 8: close the file
    '48 89 F9'                            # mov rcx, rdi             which file
    'FF 15 FE 0E 00 00'                   # call CloseHandle         ask Windows to close it

    # Step 9: print "Saved in name.txt"
    '48 89 D9'                            # mov rcx, rbx             where: the screen
    '48 8D 15 24 10 00 00'                # lea rdx, [saved]         what: the message
    '41 B8 13 00 00 00'                   # mov r8d, 19              how many bytes
    '4C 8D 0D CF 1E 00 00'                # lea r9, [count]          a place for the result
    '48 C7 44 24 20 00 00 00 00'          # mov [rsp+32], 0          an option that is not used
    'FF 15 C8 0E 00 00'                   # call WriteFile           ask Windows to write

    # Step 10: end the program
    '31 C9'                               # xor ecx, ecx             exit code 0 means success
    'FF 15 D8 0E 00 00'                   # call ExitProcess         ask Windows to end the program

    # Problem: the file could not be made
    'B9 01 00 00 00'                      # mov ecx, 1               exit code 1 means a problem
    'FF 15 CD 0E 00 00'                   # call ExitProcess         ask Windows to end the program
)

if ($question.Length -ne 19 -or $hello.Length -ne 7 -or $saved.Length -ne 17 -or $filename.Length -gt 15) {
    Write-Host 'Please keep the texts at the same length.'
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
Put-16 0x46 3                       # three sections: code, texts and memory
Put-16 0x54 240                     # size of the next part
Put-16 0x56 0x23                    # this is a program

# How Windows should load it
Put-16 0x58 0x20B                   # 64-bit format
Put-32 0x5C 512                     # size of the code
Put-32 0x60 512                     # size of the data
Put-32 0x64 512                     # size of the memory for the name
Put-32 0x68 0x1000                  # the first instruction
Put-32 0x6C 0x1000
Put-64 0x70 0x140000000             # the address where the program is loaded
Put-32 0x78 0x1000
Put-32 0x7C 512
Put-16 0x80 6                       # version numbers
Put-16 0x88 6
Put-32 0x90 0x4000                  # size in memory
Put-32 0x94 512                     # size of this header
Put-16 0x9C 3                       # a program for the command window
Put-16 0x9E 0x8100                  # data can't be run as code
Put-64 0xA0 0x100000                # memory for the stack and the heap
Put-64 0xA8 0x1000
Put-64 0xB0 0x100000
Put-64 0xB8 0x1000
Put-32 0xC4 16
Put-32 0xD0 0x2080                  # the list of Windows services that it uses
Put-32 0xD4 40
Put-32 0x128 0x2000
Put-32 0x12C 56

# The code section
Put-Text 0x148 '.text'
Put-32 0x150 512
Put-32 0x154 0x1000
Put-32 0x158 512
Put-32 0x15C 512
Put-32 0x16C 0x60000020             # may be read and run

# The section for the texts
Put-Text 0x170 '.rdata'
Put-32 0x178 512
Put-32 0x17C 0x2000
Put-32 0x180 512
Put-32 0x184 1024
Put-32 0x194 0x40000040             # may only be read

# The section for the name. It is empty, so it takes no space in the file.
Put-Text 0x198 '.data'
Put-32 0x1A0 512
Put-32 0x1A4 0x3000
Put-32 0x1BC 0xC0000080L            # may be read and changed

# ---------------------------------------------------------------
# 4. Put the code, the texts and the list of services into the file
# ---------------------------------------------------------------
$code = ($machineCode -join ' ').Split(' ') | ForEach-Object { [Convert]::ToByte($_, 16) }
Put-Bytes 512 $code

Put-Text 0x520 $question
Put-Text 0x540 $hello
Put-Text 0x550 ($saved + "`r`n")    # the message, then a new line
Put-Text 0x570 $filename

Put-32 0x480 0x2040                 # the services come from KERNEL32.dll
Put-32 0x48C 0x20B0
Put-32 0x490 0x2000
Put-Text 0x4B0 'KERNEL32.dll'
$place = 0xC0
$slot = 0
foreach ($service in 'GetStdHandle', 'ReadFile', 'WriteFile', 'CreateFileA', 'CloseHandle', 'ExitProcess') {
    Put-Text (0x400 + $place + 2) $service
    Put-64 (0x400 + $slot) (0x2000 + $place)
    Put-64 (0x440 + $slot) (0x2000 + $place)
    $place += 0x10
    $slot += 8
}

# ---------------------------------------------------------------
# 5. Save the program
# ---------------------------------------------------------------
$path = Join-Path (Get-Location).ProviderPath 'name64.exe'
[IO.File]::WriteAllBytes($path, $file)
Write-Host "Made $path ($($file.Length) bytes, with $($code.Count) bytes of machine code)."
