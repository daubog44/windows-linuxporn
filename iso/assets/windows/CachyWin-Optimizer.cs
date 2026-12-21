using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;

namespace CachyWinOptimizer
{
    internal static class Program
    {
        private const int SE_PRIVILEGE_ENABLED = 2;
        private const uint TOKEN_QUERY = 0x0008;
        private const uint TOKEN_ADJUST_PRIVILEGES = 0x0020;
        private const int SystemMemoryListInformation = 80;
        private const int MemoryPurgeStandbyList = 4;
        private const int ProcessPowerThrottling = 4;
        private const uint PROCESS_POWER_THROTTLING_CURRENT_VERSION = 1;
        private const uint PROCESS_POWER_THROTTLING_EXECUTION_SPEED = 0x1;
        private const uint PROCESS_SET_INFORMATION = 0x0200;
        private const uint PROCESS_SET_QUOTA = 0x0100;
        private const uint PROCESS_QUERY_LIMITED_INFORMATION = 0x1000;

        private static readonly ManualResetEvent StopEvent = new ManualResetEvent(false);

        private static readonly HashSet<string> TrimProtected = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
        {
            "Idle","System","Registry","smss","csrss","wininit","services","lsass","lsm",
            "svchost","fontdrvhost","dwm","explorer","sihost","CachyWin-Optimizer",
            "cachywin-control","Everything","sshd","ssh-agent","qemu-ga","QEMU-GA",
            "vmmem","vmmemWSL","wsl","wslhost","wslservice","vmwp","vmcompute","vmms",
            "argus","Zed","wezterm-gui","rustyfiles","DigUp","chrome"
        };

        private static readonly HashSet<string> EcoTarget = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
        {
            "RuntimeBroker","StartMenuExperienceHost","ShellExperienceHost","TextInputHost",
            "backgroundTaskHost","WidgetService","SearchHost","ctfmon","ApplicationFrameHost",
            "smartscreen","MicrosoftEdgeUpdate","OneDrive"
        };

        [StructLayout(LayoutKind.Sequential, Pack = 1)]
        private struct LUID { public uint LowPart; public int HighPart; }

        [StructLayout(LayoutKind.Sequential, Pack = 1)]
        private struct LUID_AND_ATTRIBUTES { public LUID Luid; public int Attributes; }

        [StructLayout(LayoutKind.Sequential, Pack = 1)]
        private struct TOKEN_PRIVILEGES { public int PrivilegeCount; public LUID_AND_ATTRIBUTES Privileges; }

        [StructLayout(LayoutKind.Sequential)]
        private struct MEMORYSTATUSEX
        {
            public uint dwLength;
            public uint dwMemoryLoad;
            public ulong ullTotalPhys;
            public ulong ullAvailPhys;
            public ulong ullTotalPageFile;
            public ulong ullAvailPageFile;
            public ulong ullTotalVirtual;
            public ulong ullAvailVirtual;
            public ulong ullAvailExtendedVirtual;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct SYSTEM_POWER_STATUS
        {
            public byte ACLineStatus;
            public byte BatteryFlag;
            public byte BatteryLifePercent;
            public byte SystemStatusFlag;
            public int BatteryLifeTime;
            public int BatteryFullLifeTime;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct PROCESS_POWER_THROTTLING_STATE
        {
            public uint Version;
            public uint ControlMask;
            public uint StateMask;
        }

        [DllImport("ntdll.dll", SetLastError = true)]
        private static extern uint NtSetTimerResolution(uint DesiredResolution, bool SetResolution, out uint CurrentResolution);

        [DllImport("ntdll.dll", SetLastError = true)]
        private static extern uint NtSetSystemInformation(int InfoClass, ref int Info, int Length);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern IntPtr GetCurrentProcess();

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern IntPtr OpenProcess(uint dwDesiredAccess, bool bInheritHandle, int dwProcessId);

        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool CloseHandle(IntPtr hObject);

        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool GlobalMemoryStatusEx(ref MEMORYSTATUSEX lpBuffer);

        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool GetSystemPowerStatus(out SYSTEM_POWER_STATUS lpSystemPowerStatus);

        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool SetProcessWorkingSetSize(IntPtr hProcess, IntPtr dwMinimumWorkingSetSize, IntPtr dwMaximumWorkingSetSize);

        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool SetProcessInformation(IntPtr hProcess, int ProcessInformationClass, ref PROCESS_POWER_THROTTLING_STATE ProcessInformation, int ProcessInformationSize);

        [DllImport("psapi.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool EmptyWorkingSet(IntPtr hProcess);

        [DllImport("user32.dll")]
        private static extern IntPtr GetForegroundWindow();

        [DllImport("user32.dll")]
        private static extern uint GetWindowThreadProcessId(IntPtr hWnd, out int lpdwProcessId);

        [DllImport("advapi32.dll", ExactSpelling = true, SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool OpenProcessToken(IntPtr h, uint acc, ref IntPtr phtok);

        [DllImport("advapi32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool LookupPrivilegeValue(string host, string name, ref LUID pluid);

        [DllImport("advapi32.dll", ExactSpelling = true, SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool AdjustTokenPrivileges(IntPtr htok, bool disall, ref TOKEN_PRIVILEGES newst, int len, IntPtr prev, IntPtr relen);

        [DllImport("kernel32.dll")]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool SetConsoleCtrlHandler(ConsoleCtrlDelegate HandlerRoutine, bool Add);

        private delegate bool ConsoleCtrlDelegate(int CtrlType);

        private static bool OnCtrlEvent(int ctrlType)
        {
            StopEvent.Set();
            return true;
        }

        private static bool EnablePrivilege(string privilegeName)
        {
            IntPtr hTok = IntPtr.Zero;
            if (!OpenProcessToken(GetCurrentProcess(), TOKEN_ADJUST_PRIVILEGES | TOKEN_QUERY, ref hTok))
                return false;
            try
            {
                TOKEN_PRIVILEGES tp = new TOKEN_PRIVILEGES();
                tp.PrivilegeCount = 1;
                tp.Privileges.Luid = new LUID();
                tp.Privileges.Attributes = SE_PRIVILEGE_ENABLED;
                if (!LookupPrivilegeValue(null, privilegeName, ref tp.Privileges.Luid))
                    return false;
                return AdjustTokenPrivileges(hTok, false, ref tp, 0, IntPtr.Zero, IntPtr.Zero);
            }
            finally { if (hTok != IntPtr.Zero) CloseHandle(hTok); }
        }

        private static int ReadConfigInt(string json, string key, int defaultValue)
        {
            try
            {
                string pat = "\"" + key + "\"";
                int idx = json.IndexOf(pat, StringComparison.OrdinalIgnoreCase);
                if (idx < 0) return defaultValue;
                int colon = json.IndexOf(':', idx + pat.Length);
                if (colon < 0) return defaultValue;
                int pos = colon + 1;
                while (pos < json.Length && (json[pos] == ' ' || json[pos] == '\t' || json[pos] == '\"')) pos++;
                int start = pos;
                while (pos < json.Length && char.IsDigit(json[pos])) pos++;
                int val;
                if (pos > start && int.TryParse(json.Substring(start, pos - start), out val))
                    return val;
            }
            catch { }
            return defaultValue;
        }

        private static bool ReadConfigBool(string json, string key, bool defaultValue)
        {
            try
            {
                string pat = "\"" + key + "\"";
                int idx = json.IndexOf(pat, StringComparison.OrdinalIgnoreCase);
                if (idx < 0) return defaultValue;
                int colon = json.IndexOf(':', idx + pat.Length);
                if (colon < 0) return defaultValue;
                string tail = json.Substring(colon + 1, Math.Min(16, json.Length - colon - 1)).Trim().ToLowerInvariant();
                if (tail.StartsWith("true")) return true;
                if (tail.StartsWith("false")) return false;
            }
            catch { }
            return defaultValue;
        }

        private static string ReadConfigStr(string json, string key, string defaultValue)
        {
            try
            {
                string pat = "\"" + key + "\"";
                int idx = json.IndexOf(pat, StringComparison.OrdinalIgnoreCase);
                if (idx < 0) return defaultValue;
                int colon = json.IndexOf(':', idx + pat.Length);
                if (colon < 0) return defaultValue;
                int q1 = json.IndexOf('\"', colon + 1);
                if (q1 < 0) return defaultValue;
                int q2 = json.IndexOf('\"', q1 + 1);
                if (q2 > q1 + 1) return json.Substring(q1 + 1, q2 - q1 - 1).Trim();
            }
            catch { }
            return defaultValue;
        }

        private static void RunPowerCfg(string args)
        {
            try
            {
                ProcessStartInfo psi = new ProcessStartInfo("powercfg.exe", args);
                psi.UseShellExecute = false;
                psi.CreateNoWindow = true;
                Process p = Process.Start(psi);
                if (p != null) { p.WaitForExit(4000); p.Dispose(); }
            }
            catch { }
        }

        private static bool IsOnBattery()
        {
            SYSTEM_POWER_STATUS sps;
            if (GetSystemPowerStatus(out sps))
            {
                if (sps.BatteryFlag != 128 && sps.ACLineStatus == 0)
                    return true;
            }
            return false;
        }

        private static void ApplyPowerProfile(bool useUltimate, string ultimateGuid, string balancedGuid, uint timer100ns, out uint curRes)
        {
            curRes = 0;
            if (useUltimate)
            {
                RunPowerCfg("-setactive " + ultimateGuid);
                NtSetTimerResolution(timer100ns, true, out curRes);
            }
            else
            {
                NtSetTimerResolution(timer100ns, false, out curRes);
                RunPowerCfg("-setactive " + balancedGuid);
            }
        }

        private static void RunSmartTrimAndEcoQos(bool doTrim, bool doEco)
        {
            int fgPid = 0;
            try
            {
                IntPtr fg = GetForegroundWindow();
                if (fg != IntPtr.Zero) GetWindowThreadProcessId(fg, out fgPid);
            }
            catch { }

            foreach (Process p in Process.GetProcesses())
            {
                try
                {
                    if (p.Id <= 4 || p.Id == fgPid) { p.Dispose(); continue; }
                    string name = p.ProcessName;

                    if (doEco && EcoTarget.Contains(name))
                    {
                        IntPtr h = OpenProcess(PROCESS_SET_INFORMATION | PROCESS_QUERY_LIMITED_INFORMATION, false, p.Id);
                        if (h != IntPtr.Zero)
                        {
                            PROCESS_POWER_THROTTLING_STATE pts = new PROCESS_POWER_THROTTLING_STATE();
                            pts.Version = PROCESS_POWER_THROTTLING_CURRENT_VERSION;
                            pts.ControlMask = PROCESS_POWER_THROTTLING_EXECUTION_SPEED;
                            pts.StateMask = PROCESS_POWER_THROTTLING_EXECUTION_SPEED;
                            SetProcessInformation(h, ProcessPowerThrottling, ref pts, Marshal.SizeOf(typeof(PROCESS_POWER_THROTTLING_STATE)));
                            CloseHandle(h);
                        }
                    }

                    if (doTrim && !TrimProtected.Contains(name) && p.WorkingSet64 > 25L * 1024L * 1024L)
                    {
                        IntPtr h = OpenProcess(PROCESS_SET_QUOTA | PROCESS_QUERY_LIMITED_INFORMATION, false, p.Id);
                        if (h != IntPtr.Zero)
                        {
                            EmptyWorkingSet(h);
                            CloseHandle(h);
                        }
                    }
                }
                catch { }
                finally { p.Dispose(); }
            }
        }

        [STAThread]
        public static void Main(string[] args)
        {
            bool createdNew;
            using (Mutex mutex = new Mutex(true, "Global\\CachyWinOptimizerSingleton", out createdNew))
            {
                if (!createdNew) return;

                SetConsoleCtrlHandler(OnCtrlEvent, true);
                AppDomain.CurrentDomain.ProcessExit += delegate { StopEvent.Set(); };

                uint timer100ns = 5000;
                int checkSec = 30;
                ulong freeThresholdMB = 1024;
                string powerMode = "auto";
                bool smartTrimEnabled = true;
                bool ecoQosEnabled = true;
                string ultimateGuid = "";
                string balancedGuid = "381b4222-f694-41f0-9685-ff5bb260df2e";
                string cfgPath = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "config.json");
                DateTime lastCfgWrite = DateTime.MinValue;

                MEMORYSTATUSEX msInit = new MEMORYSTATUSEX();
                msInit.dwLength = (uint)Marshal.SizeOf(typeof(MEMORYSTATUSEX));
                if (GlobalMemoryStatusEx(ref msInit))
                {
                    ulong totalMB = msInit.ullTotalPhys / (1024UL * 1024UL);
                    if (totalMB <= 6144UL)
                        freeThresholdMB = Math.Max(512UL, totalMB / 5UL);
                }

                Action reloadConfig = delegate
                {
                    if (!File.Exists(cfgPath)) return;
                    try
                    {
                        DateTime wt = File.GetLastWriteTimeUtc(cfgPath);
                        if (wt == lastCfgWrite) return;
                        lastCfgWrite = wt;
                        string cfg = File.ReadAllText(cfgPath);
                        int t = ReadConfigInt(cfg, "timerResolution100ns", ReadConfigInt(cfg, "timer100ns", (int)timer100ns));
                        if (t >= 5000 && t <= 156250) timer100ns = (uint)t;
                        int s = ReadConfigInt(cfg, "standbyCheckSec", checkSec);
                        if (s >= 5 && s <= 600) checkSec = s;
                        int f = ReadConfigInt(cfg, "freeThresholdMB", (int)freeThresholdMB);
                        if (f >= 256 && f <= 32768) freeThresholdMB = (ulong)f;
                        powerMode = ReadConfigStr(cfg, "powerMode", powerMode).ToLowerInvariant();
                        smartTrimEnabled = ReadConfigBool(cfg, "smartTrimEnabled", smartTrimEnabled);
                        ecoQosEnabled = ReadConfigBool(cfg, "ecoQosEnabled", ecoQosEnabled);
                        ultimateGuid = ReadConfigStr(cfg, "ultimatePlanGuid", ultimateGuid);
                        balancedGuid = ReadConfigStr(cfg, "balancedPlanGuid", balancedGuid);
                    }
                    catch { }
                };

                reloadConfig();

                bool canPurge = EnablePrivilege("SeProfileSingleProcessPrivilege");
                EnablePrivilege("SeDebugPrivilege");
                bool onBattery = IsOnBattery();
                bool currentUltimate = (powerMode == "ultimate") || (powerMode == "auto" && !onBattery);
                uint curRes = 0;
                ApplyPowerProfile(currentUltimate, ultimateGuid, balancedGuid, timer100ns, out curRes);

                string logPath = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "optimizer.log");
                try
                {
                    File.WriteAllText(logPath, string.Format(
                        "{0:yyyy-MM-dd HH:mm:ss} Started v34 PID={1} TimerReq={2} TimerCur={3} ThresholdMB={4} PurgePriv={5} Mode={6} SmartTrim={7} EcoQoS={8}{9}",
                        DateTime.Now, Process.GetCurrentProcess().Id,
                        timer100ns, curRes, freeThresholdMB, canPurge,
                        currentUltimate ? "Ultimate(0.5ms)" : "Balanced", smartTrimEnabled, ecoQosEnabled, Environment.NewLine));
                }
                catch { }

                SetProcessWorkingSetSize(GetCurrentProcess(), new IntPtr(-1), new IntPtr(-1));

                DateTime lastPurge = DateTime.MinValue;
                DateTime lastTrim = DateTime.MinValue;
                int elapsedSec = 0;

                while (!StopEvent.WaitOne(5000))
                {
                    elapsedSec += 5;
                    reloadConfig();

                    bool nowBattery = IsOnBattery();
                    bool desiredUltimate = (powerMode == "ultimate") || (powerMode == "auto" && !nowBattery);
                    if (desiredUltimate != currentUltimate || nowBattery != onBattery)
                    {
                        onBattery = nowBattery;
                        currentUltimate = desiredUltimate;
                        uint tmpRes = 0;
                        ApplyPowerProfile(currentUltimate, ultimateGuid, balancedGuid, timer100ns, out tmpRes);
                        try
                        {
                            File.AppendAllText(logPath, string.Format("{0:yyyy-MM-dd HH:mm:ss} PowerSwitch -> {1}{2}",
                                DateTime.Now, currentUltimate ? "Ultimate(0.5ms)" : "Balanced", Environment.NewLine));
                        }
                        catch { }
                    }

                    if (elapsedSec < checkSec) continue;
                    elapsedSec = 0;

                    MEMORYSTATUSEX ms = new MEMORYSTATUSEX();
                    ms.dwLength = (uint)Marshal.SizeOf(typeof(MEMORYSTATUSEX));
                    if (GlobalMemoryStatusEx(ref ms))
                    {
                        ulong availMB = ms.ullAvailPhys / (1024UL * 1024UL);
                        if ((smartTrimEnabled || ecoQosEnabled) && (DateTime.UtcNow - lastTrim).TotalSeconds >= 60 && (ms.dwMemoryLoad >= 55 || availMB < freeThresholdMB))
                        {
                            RunSmartTrimAndEcoQos(smartTrimEnabled, ecoQosEnabled);
                            lastTrim = DateTime.UtcNow;
                            SetProcessWorkingSetSize(GetCurrentProcess(), new IntPtr(-1), new IntPtr(-1));
                        }

                        if (canPurge && (DateTime.UtcNow - lastPurge).TotalSeconds >= 60 && availMB < freeThresholdMB)
                        {
                            int cmd = MemoryPurgeStandbyList;
                            NtSetSystemInformation(SystemMemoryListInformation, ref cmd, sizeof(int));
                            lastPurge = DateTime.UtcNow;
                        }
                    }
                }

                uint dummy = 0;
                if (currentUltimate) NtSetTimerResolution(timer100ns, false, out dummy);
            }
        }
    }
}
