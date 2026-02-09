import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:camera/camera.dart';
import 'dart:async';
import 'dart:io';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter/foundation.dart';
import 'camera_roll.dart';

void main() {
  runApp(CameraStreamApp());
}

class CameraStreamApp extends StatelessWidget {
  const CameraStreamApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CCTV Camera Stream Viewer',
      theme: ThemeData.dark(),
      home: HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  @override
  State<HomeScreen> createState() => _HomeScreenState();
  const HomeScreen({super.key});
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _urlController = TextEditingController();
  List<String> _savedUrls = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadSavedUrls();
  }

  void _openDeviceCamera() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => DeviceCameraScreen()),
    );
  }

  Future<void> _loadSavedUrls() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _savedUrls = prefs.getStringList('savedUrls') ?? [];
      _loading = false;
    });
  }

  Future<void> _saveUrl(String url) async {
    if (url.isEmpty || _savedUrls.contains(url)) return;
    setState(() {
      _savedUrls.add(url);
    });
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    await prefs.setStringList('savedUrls', _savedUrls);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('CCTV Camera Stream Viewer'),
        actions: [
          IconButton(
            icon: Icon(Icons.info_outline),
            tooltip: 'About',
            onPressed: () {
              showAboutDialog(
                context: context,
                applicationName: 'CCTV Camera Stream Viewer',
                applicationVersion: '1.0.0',
                children: [
                  Text(
                    'View MJPEG/RTSP camera streams, save URLs, use your device camera, record, take snapshots, and apply filters!',
                  ),
                ],
              );
            },
          ),
          IconButton(
            icon: Icon(Icons.camera_alt),
            tooltip: 'Open Device Camera',
            onPressed: _openDeviceCamera,
          ),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _urlController,
                    decoration: InputDecoration(
                      labelText: 'Camera Stream URL (MJPEG)',
                      border: OutlineInputBorder(),
                      hintText: 'e.g. http://192.168.1.2:8080/video',
                      suffixIcon: IconButton(
                        icon: Icon(Icons.save),
                        tooltip: 'Save URL',
                        onPressed: () {
                          _saveUrl(_urlController.text.trim());
                          _urlController.clear();
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

// Device camera preview screen (to be implemented)
class DeviceCameraScreen extends StatefulWidget {
  @override
  State<DeviceCameraScreen> createState() => _DeviceCameraScreenState();
  const DeviceCameraScreen({super.key});
}

class _DeviceCameraScreenState extends State<DeviceCameraScreen> {
  HttpServer? _streamServer;
  final int _streamPort = 8081;
  bool _streaming = false;
  String? _streamUrl;
  Future<void> _startStreaming() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Privacy Warning'),
        content: Text(
          'Streaming your camera exposes your device to anyone with access to the stream URL. Only use this feature on trusted networks.',
        ),
        actions: [
          TextButton(
            child: Text('Cancel'),
            onPressed: () => Navigator.pop(context, false),
          ),
          TextButton(
            child: Text('Proceed'),
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;

    // MJPEG streaming
    Future<Response> handler(Request request) async {
      if (_controller == null || !_controller!.value.isInitialized) {
        return Response.notFound('Camera not initialized');
      }
      final headers = {
        'Content-Type': 'multipart/x-mixed-replace; boundary=frame',
      };
      // Stream frames
      Stream<List<int>> frameStream() async* {
        while (_streaming &&
            _controller != null &&
            _controller!.value.isInitialized) {
          final file = await _controller!.takePicture();
          final bytes = await file.readAsBytes();
          yield utf8.encode('--frame\r\nContent-Type: image/jpeg\r\n\r\n');
          yield bytes;
          yield utf8.encode('\r\n');
          await Future.delayed(Duration(milliseconds: 100));
        }
      }

      return Response.ok(frameStream(), headers: headers);
    }

    _streamServer = await shelf_io.serve(handler, '0.0.0.0', _streamPort);
    setState(() {
      _streaming = true;
      _streamUrl =
          'http://${_streamServer!.address.address}:${_streamServer!.port}/';
    });
    _showStreamUrlPopup();
  }

  Future<void> _stopStreaming() async {
    await _streamServer?.close(force: true);
    setState(() {
      _streaming = false;
      _streamUrl = null;
    });
  }

  void _showStreamUrlPopup() {
    if (_streamUrl == null) return;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Camera Stream URL'),
        content: SelectableText(_streamUrl!),
        actions: [
          TextButton(
            child: Text('Close'),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }

  CameraController? _controller;
  List<CameraDescription>? _cameras;
  bool _isRecording = false;
  XFile? _lastPicture;
  XFile? _lastVideo;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    WidgetsFlutterBinding.ensureInitialized();
    // Windows and macOS: show unsupported message
    if (Platform.isWindows || Platform.isMacOS) {
      if (!mounted) return;
      setState(() {
        _loading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Device camera preview is not supported on this platform.',
          ),
        ),
      );
      return;
    }
    // Request permissions for camera and microphone if not web
    if (!kIsWeb) {
      final cameraStatus = await Permission.camera.request();
      final micStatus = await Permission.microphone.request();
      if (!cameraStatus.isGranted || !micStatus.isGranted) {
        if (!mounted) return;
        setState(() {
          _loading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Camera or microphone permission denied.')),
        );
        return;
      }
    }
    _cameras = await availableCameras();
    if (_cameras != null && _cameras!.isNotEmpty) {
      _controller = CameraController(_cameras![0], ResolutionPreset.high);
      await _controller!.initialize();
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
    });
  }

  Future<List<String>> scanLocalCameraStreams({int port = 8081}) async {
    final List<String> found = [];
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
      );
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          final subnet = addr.address.split('.');
          if (subnet.length == 4) {
            for (int i = 1; i < 255; i++) {
              final ip = '${subnet[0]}.${subnet[1]}.${subnet[2]}.$i';
              final url = 'http://$ip:$port/';
              try {
                final response = await HttpClient()
                    .getUrl(Uri.parse(url))
                    .then((req) => req.close());
                if (response.statusCode == 200) {
                  found.add(url);
                }
              } catch (_) {}
            }
          }
        }
      }
    } catch (_) {}
    return found;
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _takePicture() async {
    if (_controller == null || !_controller!.value.isInitialized) return;
    final file = await _controller!.takePicture();
    if (!mounted) return;
    setState(() {
      _lastPicture = file;
    });
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Picture taken!')));
  }

  Future<void> _startStopRecording() async {
    if (_controller == null || !_controller!.value.isInitialized) return;
    if (_isRecording) {
      final file = await _controller!.stopVideoRecording();
      if (!mounted) return;
      setState(() {
        _isRecording = false;
        _lastVideo = file;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Recording stopped!')));
    } else {
      await _controller!.prepareForVideoRecording();
      await _controller!.startVideoRecording();
      if (!mounted) return;
      setState(() {
        _isRecording = true;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Recording started!')));
    }
  }

  void openCameraRoll() async {
    try {
      await CameraRoll.openCameraRollFolder();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to open camera roll: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Device Camera')),
      body: _loading
          ? Center(child: CircularProgressIndicator())
          : (Platform.isWindows || Platform.isMacOS)
          ? Center(
              child: Text(
                'Device camera preview is not supported on this platform.',
              ),
            )
          : Column(
              children: [
                if (_controller != null && _controller!.value.isInitialized)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      IconButton(
                        icon: Icon(Icons.camera),
                        tooltip: 'Take Picture',
                        onPressed: _takePicture,
                      ),
                      IconButton(
                        icon: Icon(
                          _isRecording ? Icons.stop : Icons.fiber_manual_record,
                        ),
                        tooltip: _isRecording
                            ? 'Stop Recording'
                            : 'Start Recording',
                        color: _isRecording ? Colors.red : null,
                        onPressed: _startStopRecording,
                      ),
                      IconButton(
                        icon: Icon(Icons.photo_library),
                        tooltip: 'Open Camera Roll',
                        onPressed: openCameraRoll,
                      ),
                      IconButton(
                        icon: Icon(_streaming ? Icons.stop_circle : Icons.wifi),
                        tooltip: _streaming
                            ? 'Stop Streaming'
                            : 'Stream Camera',
                        onPressed: _streaming
                            ? _stopStreaming
                            : _startStreaming,
                      ),
                      if (_streamUrl != null)
                        IconButton(
                          icon: Icon(Icons.link),
                          tooltip: 'Show Stream URL',
                          onPressed: _showStreamUrlPopup,
                        ),
                    ],
                  ),
                if (_lastPicture != null)
                  Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: Column(
                      children: [
                        Text('Last Picture:'),
                        kIsWeb
                            ? Image.network(_lastPicture!.path, height: 100)
                            : Image.file(File(_lastPicture!.path), height: 100),
                      ],
                    ),
                  ),
                if (_lastVideo != null)
                  Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: Column(
                      children: [Text('Last Video:'), Text(_lastVideo!.path)],
                    ),
                  ),
              ],
            ),
    );
  }
}
