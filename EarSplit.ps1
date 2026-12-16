# EarSplit - PC audio in one earbud, iPhone audio in the other.
# Run: right-click this file > Run with PowerShell. Needs Windows 10 version 2004 or later.
#
# How it works: both earbuds stay connected to this PC as a normal stereo pair.
# The iPhone streams to the PC over Bluetooth. Each app's sound is then limited
# to the left or right channel. Nothing is installed, recorded or sent anywhere.

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$source = @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace EarSplit
{
    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDeviceEnumerator
    {
        [PreserveSig] int EnumAudioEndpoints(int flow, int mask, out IntPtr devices);
        [PreserveSig] int GetDefaultAudioEndpoint(int flow, int role, out IMMDevice device);
    }

    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDevice
    {
        [PreserveSig] int Activate(ref Guid iid, int clsCtx, IntPtr args, [MarshalAs(UnmanagedType.IUnknown)] out object instance);
        [PreserveSig] int OpenPropertyStore(int access, out IPropertyStore store);
    }

    [StructLayout(LayoutKind.Sequential, Pack = 4)]
    struct PropertyKey { public Guid FmtId; public int Pid; }

    [StructLayout(LayoutKind.Sequential)]
    struct PropVariant { public ushort Vt; public ushort R1; public ushort R2; public ushort R3; public IntPtr P1; public IntPtr P2; }

    [ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IPropertyStore
    {
        [PreserveSig] int GetCount(out int count);
        [PreserveSig] int GetAt(int index, out PropertyKey key);
        [PreserveSig] int GetValue(ref PropertyKey key, out PropVariant value);
    }

    [ComImport, Guid("77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioSessionManager2
    {
        [PreserveSig] int GetAudioSessionControl(IntPtr id, int flags, out IntPtr control);
        [PreserveSig] int GetSimpleAudioVolume(IntPtr id, int flags, out IntPtr volume);
        [PreserveSig] int GetSessionEnumerator(out IAudioSessionEnumerator sessions);
    }

    [ComImport, Guid("E2F5BB11-0570-40CA-ACDD-3AA01277DEE8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioSessionEnumerator
    {
        [PreserveSig] int GetCount(out int count);
        [PreserveSig] int GetSession(int index, [MarshalAs(UnmanagedType.IUnknown)] out object session);
    }

    [ComImport, Guid("BFB7FF88-7239-4FC9-8FA2-07C950BE9C6D"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioSessionControl2
    {
        [PreserveSig] int GetState(out int state);
        [PreserveSig] int GetDisplayName(out IntPtr name);
        [PreserveSig] int SetDisplayName(IntPtr name, IntPtr ctx);
        [PreserveSig] int GetIconPath(out IntPtr path);
        [PreserveSig] int SetIconPath(IntPtr path, IntPtr ctx);
        [PreserveSig] int GetGroupingParam(out Guid group);
        [PreserveSig] int SetGroupingParam(IntPtr group, IntPtr ctx);
        [PreserveSig] int RegisterAudioSessionNotification(IntPtr events);
        [PreserveSig] int UnregisterAudioSessionNotification(IntPtr events);
        [PreserveSig] int GetSessionIdentifier(out IntPtr id);
        [PreserveSig] int GetSessionInstanceIdentifier(out IntPtr id);
        [PreserveSig] int GetProcessId(out uint pid);
        [PreserveSig] int IsSystemSoundsSession();
    }

    [ComImport, Guid("1C158861-B533-4B30-B1CF-E853E51C59B8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IChannelAudioVolume
    {
        [PreserveSig] int GetChannelCount(out uint count);
        [PreserveSig] int SetChannelVolume(uint index, float level, IntPtr ctx);
        [PreserveSig] int GetChannelVolume(uint index, out float level);
    }

    [ComImport, Guid("C02216F6-8C67-4B5B-9D00-D008E73E0064"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioMeterInformation
    {
        [PreserveSig] int GetPeakValue(out float peak);
    }

    class Session
    {
        public string Name;
        public bool LikelyPhone;
        public float Peak;
        public uint Channels;
        public IChannelAudioVolume Volume;
    }

    static class Audio
    {
        [DllImport("ole32.dll")] static extern int PropVariantClear(ref PropVariant v);

        public static List<Session> Read(out string deviceName)
        {
            var list = new List<Session>();
            deviceName = null;
            Type t = Type.GetTypeFromCLSID(new Guid("BCDE0395-E52F-467C-8E3D-C4579291692E"));
            var devices = (IMMDeviceEnumerator)Activator.CreateInstance(t);
            IMMDevice device;
            if (devices.GetDefaultAudioEndpoint(0, 1, out device) != 0 || device == null) return list;
            deviceName = NameOf(device);

            Guid iid = typeof(IAudioSessionManager2).GUID;
            object o;
            if (device.Activate(ref iid, 23, IntPtr.Zero, out o) != 0) return list;
            IAudioSessionEnumerator sessions;
            if (((IAudioSessionManager2)o).GetSessionEnumerator(out sessions) != 0) return list;
            int count;
            sessions.GetCount(out count);
            for (int i = 0; i < count; i++)
            {
                object raw;
                if (sessions.GetSession(i, out raw) != 0 || raw == null) continue;
                var control = raw as IAudioSessionControl2;
                var volume = raw as IChannelAudioVolume;
                if (control == null || volume == null) continue;
                int state;
                if (control.GetState(out state) != 0 || state == 2) continue;

                var s = new Session();
                s.Volume = volume;
                if (volume.GetChannelCount(out s.Channels) != 0) continue;
                var meter = raw as IAudioMeterInformation;
                if (meter != null) meter.GetPeakValue(out s.Peak);

                uint pid;
                control.GetProcessId(out pid);
                if (control.IsSystemSoundsSession() == 0) s.Name = "Windows sounds";
                else if (pid == (uint)Process.GetCurrentProcess().Id) { s.Name = "EarSplit phone link"; s.LikelyPhone = true; }
                else
                {
                    try { s.Name = Process.GetProcessById((int)pid).ProcessName; }
                    catch { s.Name = "Process " + pid; }
                    if (s.Name.Equals("svchost", StringComparison.OrdinalIgnoreCase)) s.LikelyPhone = true;
                }
                list.Add(s);
            }
            return list;
        }

        static string NameOf(IMMDevice device)
        {
            IPropertyStore store;
            if (device.OpenPropertyStore(0, out store) != 0) return "Unknown device";
            var key = new PropertyKey();
            key.FmtId = new Guid("A45C254E-DF1C-4EFD-8020-67D146A850E0");
            key.Pid = 14;
            PropVariant v;
            if (store.GetValue(ref key, out v) != 0) return "Unknown device";
            string name = v.Vt == 31 ? Marshal.PtrToStringUni(v.P1) : "Unknown device";
            PropVariantClear(ref v);
            return name;
        }

        public static void Apply(Session s, string ear, float level)
        {
            if (s.Channels < 2) return;
            for (uint c = 0; c < s.Channels; c++)
            {
                // Even channels are left-side, odd are right-side on a stereo device.
                bool on = ear == "Both" || (ear == "Left" ? c % 2 == 0 : c % 2 == 1);
                float want = on ? level : 0f;
                float now;
                if (s.Volume.GetChannelVolume(c, out now) == 0 && Math.Abs(now - want) < 0.005f) continue;
                s.Volume.SetChannelVolume(c, want, IntPtr.Zero);
            }
        }
    }

    public class MainForm : Form
    {
        public ComboBox Phones = new ComboBox();
        public Button Find = new Button();
        public Button Connect = new Button();
        public Label PhoneStatus = new Label();
        Label output = new Label();
        DataGridView grid = new DataGridView();
        Button swap = new Button();
        CheckBox active = new CheckBox();
        Timer timer = new Timer();
        Dictionary<string, string[]> rules = new Dictionary<string, string[]>(StringComparer.OrdinalIgnoreCase);
        string file = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "EarSplit", "rules.txt");
        bool filling;

        public MainForm()
        {
            Text = "EarSplit";
            Font = new Font("Segoe UI", 9.5f);
            ClientSize = new Size(600, 450);
            MinimumSize = new Size(560, 400);
            StartPosition = FormStartPosition.CenterScreen;

            var l1 = new Label();
            l1.Text = "1. Phone (pair it with this PC in Bluetooth settings first)";
            l1.SetBounds(14, 12, 570, 22);
            Phones.SetBounds(14, 38, 290, 28);
            Phones.DropDownStyle = ComboBoxStyle.DropDownList;
            Find.Text = "Refresh";
            Find.SetBounds(314, 36, 90, 30);
            Connect.Text = "Connect phone";
            Connect.SetBounds(412, 36, 130, 30);
            PhoneStatus.Text = "Not connected";
            PhoneStatus.SetBounds(14, 72, 570, 40);

            var l2 = new Label();
            l2.Text = "2. Choose an ear for each sound. 'Playing' shows which row is live.";
            l2.SetBounds(14, 118, 570, 22);
            output.SetBounds(14, 142, 570, 40);

            grid.SetBounds(14, 186, 572, 210);
            grid.Anchor = AnchorStyles.Top | AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right;
            grid.AllowUserToAddRows = false;
            grid.AllowUserToDeleteRows = false;
            grid.AllowUserToResizeRows = false;
            grid.RowHeadersVisible = false;
            grid.BackgroundColor = SystemColors.Window;
            grid.AutoSizeColumnsMode = DataGridViewAutoSizeColumnsMode.Fill;
            grid.EditMode = DataGridViewEditMode.EditOnEnter;
            var app = new DataGridViewTextBoxColumn();
            app.HeaderText = "Sound from"; app.ReadOnly = true; app.FillWeight = 200;
            var live = new DataGridViewTextBoxColumn();
            live.HeaderText = "Status"; live.ReadOnly = true; live.FillWeight = 80;
            var ear = new DataGridViewComboBoxColumn();
            ear.HeaderText = "Ear"; ear.Items.AddRange("Left", "Right", "Both");
            var vol = new DataGridViewComboBoxColumn();
            vol.HeaderText = "Volume"; vol.Items.AddRange("100%", "80%", "60%", "40%", "20%", "0%");
            grid.Columns.AddRange(app, live, ear, vol);
            grid.CurrentCellDirtyStateChanged += delegate { if (grid.IsCurrentCellDirty) grid.CommitEdit(DataGridViewDataErrorContexts.Commit); };
            grid.CellValueChanged += OnCell;
            grid.DataError += delegate(object s, DataGridViewDataErrorEventArgs e) { e.ThrowException = false; };

            swap.Text = "Swap ears";
            swap.SetBounds(14, 406, 110, 32);
            swap.Anchor = AnchorStyles.Bottom | AnchorStyles.Left;
            swap.Click += OnSwap;
            active.Text = "Splitting on";
            active.Checked = true;
            active.SetBounds(140, 410, 200, 26);
            active.Anchor = AnchorStyles.Bottom | AnchorStyles.Left;
            active.CheckedChanged += delegate { Tick(); };

            Controls.AddRange(new Control[] { l1, Phones, Find, Connect, PhoneStatus, l2, output, grid, swap, active });
            LoadRules();
            timer.Interval = 500;
            timer.Tick += delegate { Tick(); };
            Shown += delegate { Tick(); timer.Start(); };
            FormClosing += delegate { timer.Stop(); Restore(); };
        }

        string[] RuleFor(Session s)
        {
            string[] r;
            if (!rules.TryGetValue(s.Name, out r))
            {
                r = new string[] { s.LikelyPhone ? "Right" : "Left", "100%" };
                rules[s.Name] = r;
            }
            return r;
        }

        static float Level(string text) { return int.Parse(text.TrimEnd('%')) / 100f; }

        void Tick()
        {
            try
            {
                string device;
                List<Session> sessions = Audio.Read(out device);
                bool mono = false;
                var peaks = new Dictionary<string, float>(StringComparer.OrdinalIgnoreCase);
                foreach (Session s in sessions)
                {
                    string[] r = RuleFor(s);
                    if (active.Checked) Audio.Apply(s, r[0], Level(r[1]));
                    else Audio.Apply(s, "Both", 1f);
                    if (s.Channels < 2) mono = true;
                    float old;
                    peaks.TryGetValue(s.Name, out old);
                    peaks[s.Name] = Math.Max(old, s.Peak);
                }
                output.ForeColor = mono ? Color.Firebrick : SystemColors.ControlText;
                output.Text = device == null ? "No sound output found. Connect the earbuds to this PC."
                    : mono ? device + " is in mono call mode. Close any app using the earbud microphone."
                    : "Playing to: " + device;
                ShowRows(peaks);
            }
            catch (Exception ex)
            {
                output.ForeColor = Color.Firebrick;
                output.Text = "Audio error: " + ex.Message;
            }
        }

        void ShowRows(Dictionary<string, float> peaks)
        {
            filling = true;
            try
            {
                var shown = new List<string>();
                for (int i = grid.Rows.Count - 1; i >= 0; i--)
                {
                    string name = (string)grid.Rows[i].Cells[0].Value;
                    if (!peaks.ContainsKey(name)) { grid.Rows.RemoveAt(i); continue; }
                    shown.Add(name);
                    string status = peaks[name] > 0.0005f ? "Playing" : "";
                    if ((string)grid.Rows[i].Cells[1].Value != status) grid.Rows[i].Cells[1].Value = status;
                }
                foreach (string name in peaks.Keys)
                    if (!shown.Contains(name))
                        grid.Rows.Add(name, peaks[name] > 0.0005f ? "Playing" : "", rules[name][0], rules[name][1]);
            }
            finally { filling = false; }
        }

        void OnCell(object sender, DataGridViewCellEventArgs e)
        {
            if (filling || e.RowIndex < 0 || e.ColumnIndex < 2) return;
            DataGridViewRow row = grid.Rows[e.RowIndex];
            rules[(string)row.Cells[0].Value] = new string[] { (string)row.Cells[2].Value, (string)row.Cells[3].Value };
            SaveRules();
        }

        void OnSwap(object sender, EventArgs e)
        {
            grid.EndEdit();
            foreach (string[] r in rules.Values)
                r[0] = r[0] == "Left" ? "Right" : r[0] == "Right" ? "Left" : "Both";
            filling = true;
            foreach (DataGridViewRow row in grid.Rows) row.Cells[2].Value = rules[(string)row.Cells[0].Value][0];
            filling = false;
            SaveRules();
            Tick();
        }

        void Restore()
        {
            try
            {
                string device;
                foreach (Session s in Audio.Read(out device)) Audio.Apply(s, "Both", 1f);
            }
            catch { }
        }

        void LoadRules()
        {
            try
            {
                if (!File.Exists(file)) return;
                foreach (string line in File.ReadAllLines(file))
                {
                    string[] p = line.Split('\t');
                    if (p.Length == 3 && Array.IndexOf(new string[] { "Left", "Right", "Both" }, p[1]) >= 0
                        && Array.IndexOf(new string[] { "100%", "80%", "60%", "40%", "20%", "0%" }, p[2]) >= 0)
                        rules[p[0]] = new string[] { p[1], p[2] };
                }
            }
            catch { }
        }

        void SaveRules()
        {
            try
            {
                Directory.CreateDirectory(Path.GetDirectoryName(file));
                var lines = new List<string>();
                foreach (KeyValuePair<string, string[]> r in rules) lines.Add(r.Key + "\t" + r.Value[0] + "\t" + r.Value[1]);
                File.WriteAllLines(file, lines.ToArray());
            }
            catch { }
        }
    }
}
'@

$script:link = $null
$script:phoneIds = @()

function Wait-Operation($operation, [type]$resultType) {
    $method = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
        $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and
        $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | Select-Object -First 1
    $task = $method.MakeGenericMethod($resultType).Invoke($null, @($operation))
    if (-not $task.Wait(20000)) { throw 'Timed out waiting for Bluetooth.' }
    $task.Result
}

function Wait-Action($action) {
    $method = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
        $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and
        $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncAction' } | Select-Object -First 1
    $task = $method.Invoke($null, @($action))
    if (-not $task.Wait(20000)) { throw 'Timed out waiting for Bluetooth.' }
}

function Update-Phones {
    try {
        $selector = [Windows.Media.Audio.AudioPlaybackConnection]::GetDeviceSelector()
        $found = Wait-Operation ([Windows.Devices.Enumeration.DeviceInformation]::FindAllAsync($selector)) ([Windows.Devices.Enumeration.DeviceInformationCollection])
        $form.Phones.Items.Clear()
        $script:phoneIds = @()
        foreach ($d in $found) {
            [void]$form.Phones.Items.Add($d.Name)
            $script:phoneIds += $d.Id
        }
        if ($form.Phones.Items.Count -gt 0) { $form.Phones.SelectedIndex = 0 }
        else { $form.PhoneStatus.Text = 'No paired phone found. Pair the iPhone in Windows Bluetooth settings, then click Refresh.' }
    } catch {
        $form.PhoneStatus.Text = 'Could not list phones: ' + $_.Exception.GetBaseException().Message
    }
}

function Disconnect-Phone {
    if ($script:link) {
        try { [void][System.IDisposable].GetMethod('Dispose').Invoke($script:link, $null) } catch { }
        $script:link = $null
    }
    $form.Connect.Text = 'Connect phone'
}

function Connect-Phone {
    if ($script:link) {
        Disconnect-Phone
        $form.PhoneStatus.Text = 'Not connected'
        return
    }
    $index = $form.Phones.SelectedIndex
    if ($index -lt 0) { $form.PhoneStatus.Text = 'Choose a phone first.'; return }
    $form.PhoneStatus.Text = 'Connecting...'
    $form.Refresh()
    try {
        $script:link = [Windows.Media.Audio.AudioPlaybackConnection]::TryCreateFromId($script:phoneIds[$index])
        if (-not $script:link) { throw 'Windows could not open this phone.' }
        Wait-Action ($script:link.StartAsync())
        $result = Wait-Operation ($script:link.OpenAsync()) ([Windows.Media.Audio.AudioPlaybackConnectionOpenResult])
        if ("$($result.Status)" -ne 'Success') { throw "Windows reported: $($result.Status)" }
        $form.Connect.Text = 'Disconnect'
        $form.PhoneStatus.Text = 'Connected. Play something on the iPhone; if needed, choose this PC in its AirPlay/output menu.'
    } catch {
        Disconnect-Phone
        $form.PhoneStatus.Text = 'Not connected. ' + $_.Exception.GetBaseException().Message
    }
}

try {
    if ($PSVersionTable.PSEdition -eq 'Core') { throw 'Please use Windows PowerShell 5.1: right-click the file and choose Run with PowerShell.' }
    if ([Environment]::OSVersion.Version.Build -lt 19041) { throw 'EarSplit needs Windows 10 version 2004 or later.' }
    Add-Type -TypeDefinition $source -ReferencedAssemblies System.Windows.Forms, System.Drawing
    Add-Type -AssemblyName System.Runtime.WindowsRuntime
    [void][Windows.Media.Audio.AudioPlaybackConnection, Windows.Media.Audio, ContentType = WindowsRuntime]
    [void][Windows.Media.Audio.AudioPlaybackConnectionOpenResult, Windows.Media.Audio, ContentType = WindowsRuntime]
    [void][Windows.Devices.Enumeration.DeviceInformation, Windows.Devices.Enumeration, ContentType = WindowsRuntime]
    [void][Windows.Devices.Enumeration.DeviceInformationCollection, Windows.Devices.Enumeration, ContentType = WindowsRuntime]

    [System.Windows.Forms.Application]::EnableVisualStyles()
    $form = New-Object EarSplit.MainForm
    $form.Find.add_Click({ Update-Phones })
    $form.Connect.add_Click({ Connect-Phone })
    $form.add_Shown({ Update-Phones })
    [void]$form.ShowDialog()
    Disconnect-Phone
} catch {
    [void][System.Windows.Forms.MessageBox]::Show($_.Exception.GetBaseException().Message, 'EarSplit could not start')
}
