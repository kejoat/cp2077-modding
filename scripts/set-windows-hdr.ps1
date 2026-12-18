# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
<#
.SYNOPSIS
    Shows or switches Windows HDR ("Use HDR") per monitor, without opening Settings.

.DESCRIPTION
    Uses the Windows display configuration API (DisplayConfigGetDeviceInfo / DisplayConfigSetDeviceInfo, advanced
    color state; on Windows 11 24H2+ the HDR-state calls with the real active color mode HDR/WCG/SDR). "enabled" means
    HDR is really active (the old advanced-color bit is also set for SDR with automatic color management). Without -Enable/-Disable it only lists the active monitors with HDR support, state and bits per
    channel. Win+Alt+B toggles HDR by hand as well.

.PARAMETER Match
    Part of the monitor's friendly name (case-insensitive) to switch, e.g. ULTRAGEAR.

.EXAMPLE
    .\scripts\set-windows-hdr.ps1
    .\scripts\set-windows-hdr.ps1 -Match ULTRAGEAR -Enable
#>
[CmdletBinding()]
param([string]$Match = '', [switch]$Enable, [switch]$Disable)
if (($Enable -or $Disable) -and -not $Match) { throw 'Pass -Match <part of the monitor name> with -Enable/-Disable.' }

if (-not ('WinHdr' -as [type])) {
Add-Type @"
using System; using System.Runtime.InteropServices; using System.Collections.Generic;
public static class WinHdr {
  [StructLayout(LayoutKind.Sequential)] struct LUID { public uint Low; public int High; }
  [StructLayout(LayoutKind.Sequential)] struct PATH_SOURCE { public LUID adapterId; public uint id; public uint modeInfoIdx; public uint statusFlags; }
  [StructLayout(LayoutKind.Sequential)] struct RATIONAL { public uint N; public uint D; }
  [StructLayout(LayoutKind.Sequential)] struct PATH_TARGET { public LUID adapterId; public uint id; public uint modeInfoIdx; public uint outputTechnology; public uint rotation; public uint scaling; public RATIONAL refreshRate; public uint scanLineOrdering; public int targetAvailable; public uint statusFlags; }
  [StructLayout(LayoutKind.Sequential)] struct PATH_INFO { public PATH_SOURCE sourceInfo; public PATH_TARGET targetInfo; public uint flags; }
  [StructLayout(LayoutKind.Explicit, Size=64)] struct MODE_INFO { [FieldOffset(0)] public uint infoType; }
  [StructLayout(LayoutKind.Sequential)] struct HEADER { public uint type; public uint size; public LUID adapterId; public uint id; }
  [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)] struct TARGET_NAME { public HEADER header; public uint flags; public uint outputTechnology; public ushort mfg; public ushort product; public uint connectorInstance; [MarshalAs(UnmanagedType.ByValTStr, SizeConst=64)] public string name; [MarshalAs(UnmanagedType.ByValTStr, SizeConst=128)] public string path; }
  [StructLayout(LayoutKind.Sequential)] struct GET_ADV { public HEADER header; public uint value; public uint colorEncoding; public uint bpc; }
  [StructLayout(LayoutKind.Sequential)] struct SET_ADV { public HEADER header; public uint value; }
  // Windows 11 24H2+ (build 26100): GET_ADVANCED_COLOR_INFO_2 (type 15), SET_HDR_STATE (type 16)
  [StructLayout(LayoutKind.Sequential)] struct GET_ADV2 { public HEADER header; public uint value; public uint colorEncoding; public uint bpc; public uint activeColorMode; }
  [DllImport("user32.dll")] static extern int GetDisplayConfigBufferSizes(uint f, out uint np, out uint nm);
  [DllImport("user32.dll")] static extern int QueryDisplayConfig(uint f, ref uint np, [Out] PATH_INFO[] p, ref uint nm, [Out] MODE_INFO[] m, IntPtr t);
  [DllImport("user32.dll")] static extern int DisplayConfigGetDeviceInfo(ref TARGET_NAME p);
  [DllImport("user32.dll")] static extern int DisplayConfigGetDeviceInfo(ref GET_ADV p);
  [DllImport("user32.dll")] static extern int DisplayConfigGetDeviceInfo(ref GET_ADV2 p);
  [DllImport("user32.dll")] static extern int DisplayConfigSetDeviceInfo(ref SET_ADV p);
  static HEADER H(uint type, int size, PATH_INFO p) { HEADER h = new HEADER(); h.type = type; h.size = (uint)size; h.adapterId = p.targetInfo.adapterId; h.id = p.targetInfo.id; return h; }
  // set: -1 = only list, 0 = off, 1 = on
  public static List<string> Run(string match, int set) {
    var o = new List<string>(); uint np, nm;
    int r = GetDisplayConfigBufferSizes(2, out np, out nm); if (r != 0) { o.Add("GetDisplayConfigBufferSizes error " + r); return o; }
    var paths = new PATH_INFO[np]; var modes = new MODE_INFO[nm];
    r = QueryDisplayConfig(2, ref np, paths, ref nm, modes, IntPtr.Zero); if (r != 0) { o.Add("QueryDisplayConfig error " + r); return o; }
    for (int i = 0; i < np; i++) {
      var p = paths[i];
      var tn = new TARGET_NAME(); tn.header = H(2, Marshal.SizeOf(typeof(TARGET_NAME)), p); DisplayConfigGetDeviceInfo(ref tn);
      // 24H2+: real mode (0 SDR, 1 WCG, 2 HDR). Older builds / failure: fall back to the old advanced-color bit,
      // which is also set for SDR with automatic color management (so it is only a guess there).
      var a2 = new GET_ADV2(); a2.header = H(15, Marshal.SizeOf(typeof(GET_ADV2)), p);
      bool v2 = DisplayConfigGetDeviceInfo(ref a2) == 0;
      string st;
      bool sup, en;
      if (v2) {
        sup = (a2.value & 16) != 0; en = a2.activeColorMode == 2;
        st = String.Format("HDR supported={0} enabled={1} mode={2} userEnabled={3} advancedColorActive={4} bpc={5}", sup, en,
          a2.activeColorMode == 2 ? "HDR" : a2.activeColorMode == 1 ? "WCG" : "SDR", (a2.value & 32) != 0, (a2.value & 2) != 0, a2.bpc);
      } else {
        var ac = new GET_ADV(); ac.header = H(9, Marshal.SizeOf(typeof(GET_ADV)), p); DisplayConfigGetDeviceInfo(ref ac);
        sup = (ac.value & 1) != 0; en = (ac.value & 2) != 0;
        st = String.Format("HDR supported={0} enabled={1} mode=legacy bpc={2}", sup, en, ac.bpc);
      }
      o.Add(String.Format("{0,-24} {1}", tn.name, st));
      if (set >= 0 && tn.name != null && match.Length > 0 && tn.name.ToUpper().Contains(match.ToUpper())) {
        if (!sup) { o.Add("  -> HDR not supported, unchanged"); continue; }
        var s = new SET_ADV(); s.header = H(v2 ? 16u : 10u, Marshal.SizeOf(typeof(SET_ADV)), p); s.value = (uint)set;
        int res = DisplayConfigSetDeviceInfo(ref s);
        o.Add("  -> HDR " + (set == 1 ? "on" : "off") + " (" + (v2 ? "SET_HDR_STATE" : "SET_ADVANCED_COLOR_STATE") + "): result " + res);
      }
    }
    return o;
  }
}
"@
}
$set = if ($Enable) { 1 } elseif ($Disable) { 0 } else { -1 }
[WinHdr]::Run($Match, $set)
