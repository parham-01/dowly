// DOWLY core is shipped as a bundled package (assets/core.b64) and
// restored by CI at build time. This placeholder keeps the repo
// buildable in structure without publishing the full core source.
import 'package:flutter/material.dart';
void main() => runApp(const MaterialApp(home: Scaffold(body: Center(child: Text('DOWLY')))));
