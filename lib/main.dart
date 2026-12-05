import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_bluetooth_serial_plus/flutter_bluetooth_serial_plus.dart';
import 'package:permission_handler/permission_handler.dart';

void main() => runApp(const TojiApp());

class RobotProtocol {
  static const int baudRate = 9600;
  static const String forward = 'F', backward = 'B', left = 'L',
      right = 'R', stop = 'S';
  static const String manual = 'X', obstacle = 'Y', line = 'Z';
  static const String hornOn = 'V', hornOff = 'v';
  // Arduino expects ONE character from '0' to '9'.
  static String speed(int level) => level.clamp(0, 9).toString();
}

class TojiApp extends StatelessWidget {
  const TojiApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'TOJI ROBOTICS',
    theme: ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xFF08090B),
      colorScheme: const ColorScheme.dark(primary: Color(0xFFE8EDF2)),
      useMaterial3: true,
    ),
    home: const RobotHome(),
  );
}

class RobotHome extends StatefulWidget {
  const RobotHome({super.key});
  @override
  State<RobotHome> createState() => _RobotHomeState();
}

class _RobotHomeState extends State<RobotHome> {
  final _bt = FlutterBluetoothSerial.instance;
  BluetoothConnection? _connection;
  List<BluetoothDevice> _devices = [];
  BluetoothDevice? _selected;
  bool _connected = false, _busy = false, _horn = false;
  String _status = 'Not connected';
  String _mode = RobotProtocol.manual;
  int _speed = 6;

  @override
  void initState() {
    super.initState();
    _initBluetooth();
  }

  Future<void> _initBluetooth() async {
    await [
      Permission.bluetooth,
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.locationWhenInUse,
    ].request();
    try {
      if (!(await _bt.isEnabled ?? false)) await _bt.requestEnable();
      await _refreshDevices();
    } catch (e) {
      _setStatus('Bluetooth permission / adapter issue');
    }
  }

  void _setStatus(String s) {
    if (mounted) setState(() => _status = s);
  }

  Future<void> _refreshDevices() async {
    try {
      final list = await _bt.getBondedDevices();
      if (!mounted) return;
      setState(() {
        _devices = list;
        _selected ??= list.where((d) =>
          (d.name ?? '').toLowerCase().contains('hc-06') ||
          (d.name ?? '').toLowerCase().contains('hc06')).firstOrNull;
      });
    } catch (_) {
      _setStatus('Could not load paired devices');
    }
  }

  Future<void> _connect() async {
    if (_selected == null || _busy) {
      _message('Pair HC-06 from Android Bluetooth settings first.');
      return;
    }
    setState(() { _busy = true; _status = 'Connecting...'; });
    try {
      final c = await BluetoothConnection.toAddress(_selected!.address);
      if (!mounted) { c.dispose(); return; }
      _connection = c;
      c.input?.listen((_) {}, onDone: () {
        if (mounted) setState(() {
          _connected = false; _status = 'Connection lost'; _horn = false;
        });
      });
      setState(() { _connected = true; _status = 'Connected • ${_selected!.name ?? "HC-06"}'; });
      // Put Arduino into manual mode and set initial speed.
      _send(RobotProtocol.manual);
      _send(RobotProtocol.speed(_speed));
    } catch (_) {
      setState(() { _connected = false; _status = 'Connection failed'; });
      _message('Connection failed. Check pairing and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disconnect() async {
    _send(RobotProtocol.stop);
    _send(RobotProtocol.hornOff);
    await _connection?.close();
    _connection = null;
    if (mounted) setState(() {
      _connected = false; _horn = false; _mode = RobotProtocol.manual;
      _status = 'Disconnected';
    });
  }

  void _send(String command) {
    if (!_connected || _connection == null) return;
    try {
      // The Arduino sketch reads single ASCII characters; no newline needed.
      _connection!.output.add(ascii.encode(command));
    } catch (_) {
      _message('Could not send Bluetooth command.');
    }
  }

  void _selectMode(String mode) {
    if (!_connected) { _message('Connect to HC-06 first.'); return; }
    _send(RobotProtocol.stop);
    _send(mode);
    setState(() { _mode = mode; _horn = false; });
  }

  void _setSpeed(int value) {
    setState(() => _speed = value);
    _send(RobotProtocol.speed(value));
  }

  void _toggleHorn() {
    if (!_connected) { _message('Connect to HC-06 first.'); return; }
    if (_horn) {
      _send(RobotProtocol.hornOff);
    } else {
      _send(RobotProtocol.hornOn);
    }
    setState(() => _horn = !_horn);
  }

  void _message(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(s), behavior: SnackBarBehavior.floating));
  }

  @override
  void dispose() {
    _connection?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(19, 18, 19, 28),
        children: [
          _header(),
          const SizedBox(height: 23),
          _connectionCard(),
          const SizedBox(height: 24),
          _heading('DRIVE MODE', 'Choose how your robot behaves'),
          const SizedBox(height: 12),
          _modeSelector(),
          const SizedBox(height: 24),
          _heading('MOVEMENT', _mode == RobotProtocol.manual
            ? 'Press and hold to move' : 'Manual controls are disabled in this mode'),
          const SizedBox(height: 12),
          _directionPad(),
          const SizedBox(height: 22),
          _heading('PERFORMANCE', 'Motor speed'),
          const SizedBox(height: 10),
          _speedCard(),
          const SizedBox(height: 14),
          _hornCard(),
          const SizedBox(height: 24),
          Center(child: Text('TOJI ROBOTICS  •  HC-06 SERIAL 9600',
            style: TextStyle(color: Colors.white.withOpacity(.30),
              fontSize: 9, letterSpacing: 1.5))),
        ],
      ),
    ),
  );

  Widget _header() => Row(children: [
    Container(width: 46, height: 46,
      decoration: _glass(15, gradient: true),
      child: const Icon(Icons.precision_manufacturing_rounded, size: 23)),
    const SizedBox(width: 12),
    const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('TOJI ROBOTICS', style: TextStyle(fontSize: 17,
        fontWeight: FontWeight.w800, letterSpacing: 1.3)),
      SizedBox(height: 3),
      Text('ROBOT CONTROL SYSTEM', style: TextStyle(fontSize: 9,
        color: Color(0xFF818B96), letterSpacing: 1.6)),
    ])),
    _statusPill(),
  ]);

  Widget _statusPill() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: _glass(30),
    child: Row(children: [
      Container(width: 7, height: 7, decoration: BoxDecoration(
        color: _connected ? const Color(0xFF6EE7A8) : const Color(0xFF69727D),
        shape: BoxShape.circle)),
      const SizedBox(width: 7),
      Text(_connected ? 'ONLINE' : 'OFFLINE',
        style: const TextStyle(fontSize: 9, letterSpacing: 1,
          fontWeight: FontWeight.bold)),
    ]),
  );

  Widget _connectionCard() => Container(
    padding: const EdgeInsets.all(16), decoration: _glass(21),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Row(children: [
        Icon(Icons.bluetooth_rounded, size: 19, color: Color(0xFFBAC6D2)),
        SizedBox(width: 8),
        Text('Bluetooth connection', style: TextStyle(fontWeight: FontWeight.w700)),
        Spacer(),
        Text('HC-06', style: TextStyle(fontSize: 10, color: Color(0xFF9AA5B1))),
      ]),
      const SizedBox(height: 13),
      DropdownButtonFormField<BluetoothDevice>(
        value: _selected, isExpanded: true, dropdownColor: const Color(0xFF20242A),
        decoration: _inputDecoration(),
        hint: const Text('Select paired HC-06 device'),
        items: _devices.map((d) => DropdownMenuItem(
          value: d, child: Text('${d.name ?? "Unknown"} • ${d.address}',
            overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11)),
        )).toList(),
        onChanged: _connected ? null : (d) => setState(() => _selected = d),
      ),
      const SizedBox(height: 11),
      Row(children: [
        Expanded(child: OutlinedButton.icon(
          onPressed: _busy || _connected ? null : _refreshDevices,
          icon: const Icon(Icons.refresh_rounded, size: 16), label: const Text('Refresh'),
          style: _outlineStyle())),
        const SizedBox(width: 9),
        Expanded(flex: 2, child: FilledButton.icon(
          onPressed: _busy ? null : (_connected ? _disconnect : _connect),
          icon: Icon(_connected ? Icons.link_off : Icons.bluetooth_connected, size: 17),
          label: Text(_busy ? 'Please wait' : (_connected ? 'Disconnect' : 'Connect')),
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFE5EAF0), foregroundColor: const Color(0xFF111419),
            padding: const EdgeInsets.symmetric(vertical: 13),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))))),
      ]),
      const SizedBox(height: 8),
      Text(_status, style: const TextStyle(color: Color(0xFF89939E), fontSize: 10)),
    ]),
  );

  Widget _heading(String small, String large) => Column(
    crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(small, style: const TextStyle(color: Color(0xFF89939E),
        fontSize: 9, letterSpacing: 2, fontWeight: FontWeight.bold)),
      const SizedBox(height: 5),
      Text(large, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
    ]);

  Widget _modeSelector() => Container(
    padding: const EdgeInsets.all(7), decoration: _glass(18),
    child: Row(children: [
      _modeButton('MANUAL', RobotProtocol.manual, Icons.gamepad_rounded),
      const SizedBox(width: 5),
      _modeButton('AVOID', RobotProtocol.obstacle, Icons.radar_rounded),
      const SizedBox(width: 5),
      _modeButton('LINE', RobotProtocol.line, Icons.linear_scale_rounded),
    ]),
  );

  Widget _modeButton(String label, String mode, IconData icon) {
    final active = _mode == mode;
    return Expanded(child: GestureDetector(
      onTap: () => _selectMode(mode),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        decoration: BoxDecoration(
          color: active ? const Color(0xFFE3E9EF) : Colors.transparent,
          borderRadius: BorderRadius.circular(12)),
        child: Column(children: [
          Icon(icon, size: 19, color: active ? const Color(0xFF111419) : const Color(0xFF9AA5B1)),
          const SizedBox(height: 5),
          Text(label, style: TextStyle(fontSize: 8, letterSpacing: .8,
            fontWeight: FontWeight.bold,
            color: active ? const Color(0xFF111419) : const Color(0xFF9AA5B1))),
        ]),
      ),
    ));
  }

  Widget _directionPad() => Opacity(
    opacity: _mode == RobotProtocol.manual ? 1 : .38,
    child: Container(
      padding: const EdgeInsets.all(17), decoration: _glass(22),
      child: Column(children: [
        _moveButton(Icons.keyboard_arrow_up_rounded, 'FORWARD', RobotProtocol.forward, wide: true),
        const SizedBox(height: 10),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          _moveButton(Icons.keyboard_arrow_left_rounded, 'LEFT', RobotProtocol.left),
          const SizedBox(width: 11),
          GestureDetector(
            onTap: () { if (_mode == RobotProtocol.manual) _send(RobotProtocol.stop); },
            child: Container(width: 76, height: 76,
              decoration: BoxDecoration(
                color: const Color(0xFF5A2228).withOpacity(.45),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFE06B75).withOpacity(.45))),
              child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.stop_rounded, color: Color(0xFFFF8992), size: 28),
                Text('STOP', style: TextStyle(color: Color(0xFFFFA2A9),
                  fontSize: 9, letterSpacing: 1, fontWeight: FontWeight.w800)),
              ]))),
          const SizedBox(width: 11),
          _moveButton(Icons.keyboard_arrow_right_rounded, 'RIGHT', RobotProtocol.right),
        ]),
        const SizedBox(height: 10),
        _moveButton(Icons.keyboard_arrow_down_rounded, 'BACKWARD', RobotProtocol.backward, wide: true),
        const SizedBox(height: 11),
        Text('Hold a direction • Release to stop',
          style: TextStyle(color: Colors.white.withOpacity(.38), fontSize: 10)),
      ]),
    ),
  );

  Widget _moveButton(IconData icon, String label, String command, {bool wide = false}) {
    return Listener(
      onPointerDown: (_) {
        if (_mode != RobotProtocol.manual) return;
        _send(command);
      },
      onPointerUp: (_) {
        if (_mode == RobotProtocol.manual) _send(RobotProtocol.stop);
      },
      onPointerCancel: (_) {
        if (_mode == RobotProtocol.manual) _send(RobotProtocol.stop);
      },
      child: Container(
        width: wide ? 150 : 76, height: 76,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(19),
          border: Border.all(color: Colors.white.withOpacity(.11)),
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
            colors: [Color(0xFF252B33), Color(0xFF111419)])),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 31, color: const Color(0xFFE2E8EF)),
          Text(label, style: const TextStyle(fontSize: 8, letterSpacing: 1,
            color: Color(0xFF9AA5B1), fontWeight: FontWeight.bold)),
        ]),
      ),
    );
  }

  Widget _speedCard() => Container(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 12), decoration: _glass(19),
    child: Column(children: [
      Row(children: [
        const Text('SPEED LEVEL', style: TextStyle(fontSize: 9,
          color: Color(0xFF9AA5B1), letterSpacing: 1.3, fontWeight: FontWeight.bold)),
        const Spacer(),
        Text('$_speed / 9', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
      ]),
      Slider(value: _speed.toDouble(), min: 0, max: 9, divisions: 9,
        activeColor: const Color(0xFFE3E9EF), inactiveColor: Colors.white.withOpacity(.10),
        onChanged: (v) => setState(() => _speed = v.round()),
        onChangeEnd: (v) => _send(RobotProtocol.speed(v.round()))),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: const [
        Text('STOP / ZERO', style: TextStyle(fontSize: 8, color: Color(0xFF78838F))),
        Text('MAXIMUM', style: TextStyle(fontSize: 8, color: Color(0xFF78838F))),
      ]),
      Text('Arduino receives one digit: ${RobotProtocol.speed(_speed)}',
        style: TextStyle(fontSize: 9, color: Colors.white.withOpacity(.34))),
    ]),
  );

  Widget _hornCard() => GestureDetector(
    onTap: _toggleHorn,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      decoration: _glass(18),
      child: Row(children: [
        Icon(Icons.campaign_rounded, color: _horn ? const Color(0xFFFFC66D) : const Color(0xFFB5C0CB)),
        const SizedBox(width: 11),
        const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Manual horn', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          SizedBox(height: 3),
          Text('Hold state toggles horn on / off', style: TextStyle(fontSize: 9, color: Color(0xFF89939E))),
        ])),
        Switch(value: _horn, onChanged: (_) => _toggleHorn(),
          activeColor: const Color(0xFFE5EAF0)),
      ]),
    ),
  );

  InputDecoration _inputDecoration() => InputDecoration(
    filled: true, fillColor: Colors.white.withOpacity(.035),
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: Colors.white.withOpacity(.08))),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: Colors.white.withOpacity(.08))),
  );

  ButtonStyle _outlineStyle() => OutlinedButton.styleFrom(
    foregroundColor: const Color(0xFFD6DDE5),
    side: BorderSide(color: Colors.white.withOpacity(.15)),
    padding: const EdgeInsets.symmetric(vertical: 13),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)));

  BoxDecoration _glass(double radius, {bool gradient = false}) => BoxDecoration(
    color: const Color(0xFF15191F).withOpacity(.90),
    gradient: gradient ? const LinearGradient(
      colors: [Color(0xFF343A43), Color(0xFF14171C)],
      begin: Alignment.topLeft, end: Alignment.bottomRight) : null,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: Colors.white.withOpacity(.09)),
    boxShadow: [BoxShadow(color: Colors.black.withOpacity(.24),
      blurRadius: 20, offset: const Offset(0, 9))]);
}
