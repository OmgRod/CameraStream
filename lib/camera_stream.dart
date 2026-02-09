import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:async';
import 'camera_roll.dart';

class CameraStreamPage extends StatefulWidget {
  final String url;
  const CameraStreamPage({super.key, required this.url});

  @override
  State<CameraStreamPage> createState() => _CameraStreamPageState();
}

class _CameraStreamPageState extends State<CameraStreamPage> {
  Uint8List? _currentFrame;
  StreamSubscription? _streamSub;
  bool _isRecording = false;
  final List<Uint8List> _recordedFrames = [];
  String _selectedFilter = 'none';
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _startStream(widget.url);
  }

  @override
  void dispose() {
    _streamSub?.cancel();
    super.dispose();
  }

  Uint8List _applyFilter(Uint8List frame, String filter) {
    // For demo: only grayscale implemented, rainbow is a color overlay
    // In production, use image/image.dart for pixel manipulation
    // Here, just return the original frame for simplicity
    // TODO: Implement real filter logic using image package

    return frame;
  }

  void _startStream(String url) async {
    setState(() {
      _error = false;
    });
    try {
      final uri = Uri.parse(url);
      final request = http.Request('GET', uri);
      final response = await request.send();
      final stream = response.stream;
      final buffer = <int>[];

      _streamSub = stream.listen(
        (chunk) {
          buffer.addAll(chunk);
          int end = buffer.indexOf(0xFFD9, 0);
          if (end != -1) {
            final frameData = buffer.sublist(0, end + 2);
            buffer.removeRange(0, end + 2);
            Uint8List frame = Uint8List.fromList(frameData);
            // Apply filter if needed
            Uint8List filteredFrame = frame;
            if (_selectedFilter != 'none') {
              filteredFrame = _applyFilter(frame, _selectedFilter);
            }
            setState(() {
              _currentFrame = filteredFrame;
              if (_isRecording) _recordedFrames.add(filteredFrame);
            });
          }
        },
        onError: (e) {
          setState(() {
            _error = true;
          });
        },
        cancelOnError: true,
      );
    } catch (e) {
      setState(() {
        _error = true;
      });
    }
  }

  void _toggleRecording() {
    setState(() {
      _isRecording = !_isRecording;
      if (!_isRecording) {
        // Save or process _recordedFrames as needed
        _recordedFrames.clear();
      }
    });
  }

  void _takeSnapshot() async {
    if (_currentFrame != null) {
      try {
        await CameraRoll.saveImage(_currentFrame!, prefix: 'stream');
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Snapshot saved to camera roll!')),
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to save snapshot: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text("Camera Stream"),
        actions: [
          IconButton(
            icon: Icon(Icons.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      body: _error
          ? Center(
              child: Text(
                'Failed to load stream.',
                style: TextStyle(color: Colors.red),
              ),
            )
          : Column(
              children: [
                Expanded(
                  child: Center(
                    child: _currentFrame != null
                        ? Image.memory(_currentFrame!)
                        : CircularProgressIndicator(),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(
                      icon: Icon(Icons.camera),
                      tooltip: 'Snapshot',
                      onPressed: _takeSnapshot,
                    ),
                    IconButton(
                      icon: Icon(
                        _isRecording ? Icons.stop : Icons.fiber_manual_record,
                      ),
                      tooltip: _isRecording
                          ? 'Stop Recording'
                          : 'Start Recording',
                      color: _isRecording ? Colors.red : null,
                      onPressed: _toggleRecording,
                    ),
                    DropdownButton<String>(
                      value: _selectedFilter,
                      items: [
                        DropdownMenuItem(
                          value: 'none',
                          child: Text('No Filter'),
                        ),
                        DropdownMenuItem(
                          value: 'grayscale',
                          child: Text('Grayscale'),
                        ),
                        DropdownMenuItem(
                          value: 'rainbow',
                          child: Text('Rainbow'),
                        ),
                        // Add more filters as needed
                      ],
                      onChanged: (val) {
                        setState(() {
                          _selectedFilter = val ?? 'none';
                        });
                        // Apply filter to stream (to be implemented)
                      },
                    ),
                  ],
                ),
                SizedBox(height: 8),
              ],
            ),
    );
  }
}
