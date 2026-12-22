$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
public class SigScan {
    public static long Find(byte[] data, byte[] pat, bool[] wild, long start) {
        int pl = pat.Length;
        for (long i = start; i <= data.Length - pl; i++) {
            bool ok = true;
            for (int j = 0; j < pl; j++) { if (!wild[j] && data[i+j] != pat[j]) { ok = false; break; } }
            if (ok) return i;
        }
        return -1;
    }
    public static long[] FindRvaTable(string path) {
        byte[] b = System.IO.File.ReadAllBytes(path);
        int pe = BitConverter.ToInt32(b, 0x3C);
        int nsec = BitConverter.ToInt16(b, pe + 6);
        int opt = BitConverter.ToInt16(b, pe + 20);
        int secStart = pe + 24 + opt;
        var list = new List<long>();
        for (int s = 0; s < nsec; s++) {
            int o = secStart + s * 40;
            list.Add(BitConverter.ToInt32(b, o + 8));
            list.Add(BitConverter.ToInt32(b, o + 12));
            list.Add(BitConverter.ToInt32(b, o + 16));
            list.Add(BitConverter.ToInt32(b, o + 20));
        }
        return list.ToArray();
    }
    public static long OffsetToRva(long[] t, long off) {
        for (int i = 0; i + 3 < t.Length; i += 4) {
            if (off >= t[i+2] && off < t[i+2] + t[i+3]) return t[i] + (off - t[i+2]);
        }
        return -1;
    }
    public static long RvaToOffset(long[] t, long rva) {
        for (int i = 0; i + 3 < t.Length; i += 4) {
            if (rva >= t[i] && rva < t[i] + t[i+1] && (rva - t[i]) < t[i+3]) return t[i+2] + (rva - t[i]);
        }
        return -1;
    }
    public static string Hex(byte[] data, long off, int n) {
        var sb = new System.Text.StringBuilder();
        for (int i = 0; i < n; i++) sb.Append(data[off+i].ToString("X2") + " ");
        return sb.ToString();
    }
}
"@
function ParsePat([string]$s) {
    $tok = $s.Split(' ')
    $pat = New-Object byte[] $tok.Count
    $wild = New-Object bool[] $tok.Count
    for ($i = 0; $i -lt $tok.Count; $i++) {
        if ($tok[$i] -eq '?') { $wild[$i] = $true; $pat[$i] = 0 }
        else { $wild[$i] = $false; $pat[$i] = [Convert]::ToByte($tok[$i], 16) }
    }
    return @($pat, $wild)
}
$exe20 = 'D:\C5S1\28.20-CL-31165234\FortniteGame\Binaries\Win64\FortniteClient-Win64-Shipping.exe'
$exe30 = 'D:\Ch5S1\Fortnite 28.30\FortniteGame\Binaries\Win64\FortniteClient-Win64-Shipping.exe'
if (-not (Test-Path $exe20)) { $exe20 = (Get-ChildItem 'D:\C5S1\28.20-CL-31165234' -Recurse -Filter 'FortniteClient-Win64-Shipping.exe' | Select-Object -First 1).FullName }
Write-Output ("exe20: " + $exe20)
Write-Output ("exe30: " + $exe30)
$b20 = [System.IO.File]::ReadAllBytes($exe20)
$t20 = [SigScan]::FindRvaTable($exe20)
$rw = ParsePat '48 89 5C 24 08 48 89 74 24 10 57 48 83 EC ? 48 8B F1 41 8B D8 48 8B 0D ? ? ? ?'
$hits = @()
$pos = 0
while ($true) { $f = [SigScan]::Find($b20, $rw[0], $rw[1], $pos); if ($f -lt 0) { break }; $hits += $f; $pos = $f + 1; if ($hits.Count -ge 5) { break } }
$h = @(); foreach ($x in $hits) { $h += ("rva 0x" + [SigScan]::OffsetToRva($t20, $x).ToString('X')) }
Write-Output ("realloc hits in 28.20: " + ($h -join ', '))
if ($hits.Count -ge 1) {
    $reallocRva = [SigScan]::OffsetToRva($t20, $hits[0])
    $base20 = 0x7ff63da7a94c - $reallocRva
    Write-Output ("computed 28.20 runtime base: 0x" + $base20.ToString('X'))
    foreach ($pair in @(@('StaticLoadObject', 0x7ff63ae3e2d8), @('SpawnActor', 0x7ff63b417358), @('StaticFindObject', 0x7ff63a9ed5c0), @('GObjects', 0x7ff64ae59ac0), @('NameCtor', 0x7ff63d3e3de0))) {
        $rva = [int64]$pair[1] - $base20
        if ($rva -gt 0 -and $rva -lt $b20.Length) {
            $o = [SigScan]::RvaToOffset($t20, $rva)
            Write-Output ($pair[0] + " rva2820 0x" + $rva.ToString('X') + " bytes: " + [SigScan]::Hex($b20, $o, 48))
        } else { Write-Output ($pair[0] + " BAD rva 0x" + $rva.ToString('X')) }
    }
    # now read same RVAs from the 28.30 exe to see if bytes still match (they may have shifted)
    $b30 = [System.IO.File]::ReadAllBytes($exe30)
    $t30 = [SigScan]::FindRvaTable($exe30)
    foreach ($pair in @(@('StaticLoadObject', 0x7ff63ae3e2d8), @('SpawnActor', 0x7ff63b417358), @('StaticFindObject', 0x7ff63a9ed5c0), @('GObjects', 0x7ff64ae59ac0))) {
        $rva = [int64]$pair[1] - $base20
        $o30 = [SigScan]::RvaToOffset($t30, $rva)
        $o20 = [SigScan]::RvaToOffset($t20, $rva)
        Write-Output ($pair[0] + " rva 0x" + $rva.ToString('X') + " 28.20 bytes: " + [SigScan]::Hex($b20, $o20, 32))
        Write-Output ($pair[0] + " rva 0x" + $rva.ToString('X') + " 28.30 bytes: " + [SigScan]::Hex($b30, $o30, 32))
    }
}
Write-Output "DONE"
