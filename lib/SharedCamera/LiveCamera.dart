
import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';

class LiveCamera extends StatelessWidget {
  final String childId;
  final String kindergartenId;

  const LiveCamera({
    super.key,
    required this.childId,
    this.kindergartenId = '8Q7bnU6zLpENqM4XseTO',
  });

  static const Color purple = Color(0xFFAA6BD5);
  static const Color background = Color(0xFFF3F2F8);
  static const Color videoBorder = Color(0xFF75A9E8);

  @override
  Widget build(BuildContext context) {
    final database = FirebaseDatabase.instance;

    return Scaffold(
      backgroundColor: background,

      appBar: AppBar(
        backgroundColor: purple,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Live Camera',
          style: TextStyle(
            fontWeight: FontWeight.bold,
          ),
        ),
      ),

      body: StreamBuilder<DatabaseEvent>(
        stream: database.ref('childStatus/$childId').onValue,
        builder: (context, statusSnapshot) {
          if (statusSnapshot.hasError) {
            return _buildMessage('Error loading child status');
          }

          if (statusSnapshot.connectionState ==
              ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: purple),
            );
          }

          final rawData = statusSnapshot.data?.snapshot.value;

          final Map<dynamic, dynamic> statusData =
          rawData is Map ? rawData : {};

          final bool identified =
              statusData['identified'] == true;

          if (!identified) {
            return _buildMessage('Child is not identified');
          }

          final String currentCartId =
              statusData['currentCartId']?.toString() ?? '';

          // Show camera preview even if no cart is linked.
          if (currentCartId.isEmpty) {
            return _buildCameraLayout(context, '');
          }

          return StreamBuilder<DatabaseEvent>(
            stream: database
                .ref('cartDevices/$currentCartId/cameraUrl')
                .onValue,
            builder: (context, cameraSnapshot) {
              if (cameraSnapshot.hasError) {
                return _buildMessage(
                  'Error loading camera information',
                );
              }

              if (cameraSnapshot.connectionState ==
                  ConnectionState.waiting) {
                return const Center(
                  child: CircularProgressIndicator(color: purple),
                );
              }

              final cameraUrl = cameraSnapshot.data
                  ?.snapshot.value
                  ?.toString() ??
                  '';

              return _buildCameraLayout(context, cameraUrl);
            },
          );
        },
      ),
    );
  }

  Widget _buildCameraLayout(
      BuildContext context,
      String cameraUrl,
      ) {
    final bool hasCameraUrl = cameraUrl.trim().isNotEmpty;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 28,
        ),
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.black,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: videoBorder,
              width: 3,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.10),
                blurRadius: 12,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: AspectRatio(
              aspectRatio: 16 / 10,
              child: Stack(
                children: [
                  Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          hasCameraUrl
                              ? Icons.videocam
                              : Icons.videocam_off,
                          color: Colors.white70,
                          size: 65,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          hasCameraUrl
                              ? 'Waiting for video stream...'
                              : 'Camera is not available yet',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Camera status
                  Positioned(
                    top: 12,
                    left: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: hasCameraUrl
                            ? Colors.red
                            : Colors.grey.shade700,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        hasCameraUrl ? 'WAITING' : 'OFFLINE',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),

                  // Fullscreen button
                  Positioned(
                    top: 8,
                    right: 8,
                    child: IconButton(
                      onPressed: () {
                        showDialog(
                          context: context,
                          builder: (dialogContext) {
                            return Dialog.fullscreen(
                              backgroundColor: Colors.black,
                              child: Stack(
                                children: [
                                  const Center(
                                    child: Text(
                                      'Camera preview will appear here',
                                      style: TextStyle(
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    top: 35,
                                    right: 15,
                                    child: IconButton(
                                      onPressed: () {
                                        Navigator.pop(
                                          dialogContext,
                                        );
                                      },
                                      icon: const Icon(
                                        Icons.fullscreen_exit,
                                        color: Colors.white,
                                        size: 30,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        );
                      },
                      icon: const Icon(
                        Icons.fullscreen,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMessage(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 16,
            color: Colors.black54,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
