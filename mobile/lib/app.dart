import 'package:flutter/material.dart';

class NexusApp extends StatelessWidget {
  const NexusApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'NEXUS Remote',
      home: Scaffold(
        backgroundColor: Color(0xff101625),
        body: Center(
          child: Text(
            'NEXUS Remote',
            style: TextStyle(color: Color(0xff75f1cd), fontSize: 30),
          ),
        ),
      ),
    );
  }
}
