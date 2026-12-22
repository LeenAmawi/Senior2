
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class Notifications extends StatelessWidget {
  const Notifications({super.key});

  static const Color purple = Color(0xFFAA6BD5);

  String _getIconCharacter(String type) {
    switch (type) {
      case 'identified':
        return String.fromCharCode(0xF634);
      case 'sleeping':
        return String.fromCharCode(0xF216);
      case 'obstacle':
        return String.fromCharCode(0xF02A0);
      default:
        return String.fromCharCode(0xE7F4);
    }
  }

  Color _getColor(String type) {
    switch (type) {
      case 'identified':
        return const Color(0xFF155EEF);
      case 'sleeping':
        return const Color(0xFFD4DF00);
      case 'obstacle':
        return const Color(0xFFE53935);
      default:
        return purple;
    }
  }

  String _getSensorMessage(String type, String childName) {
    switch (type) {
      case 'identified':
        return '$childName identified successfully';
      case 'sleeping':
        return '$childName is sleeping';
      case 'obstacle':
        return '$childName - Obstacle detected';
      default:
        return childName;
    }
  }

  String _formatTime(dynamic timestamp) {
    final int? milliseconds = timestamp is num
        ? timestamp.toInt()
        : int.tryParse(timestamp?.toString() ?? '');

    if (milliseconds == null) return '';

    final date = DateTime.fromMillisecondsSinceEpoch(milliseconds);

    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final minute = date.minute.toString().padLeft(2, '0');
    final period = date.hour >= 12 ? 'Pm' : 'Am';

    return '$hour:$minute $period';
  }

  Widget _buildNotificationCard(
      Map<String, dynamic> notification,
      ) {
    final String type =
        notification['type']?.toString().toLowerCase().trim() ?? '';

    final String childName =
        notification['childName']?.toString() ?? 'Child';

    final bool wheelLock = notification['wheelLock'] == true;

    final Color color = _getColor(type);

    final String storedMessage =
        notification['message']?.toString().trim() ?? '';

    final String message = storedMessage.isNotEmpty
        ? storedMessage
        : _getSensorMessage(type, childName);

    final String time = _formatTime(notification['createdAt']);

    return Container(
      margin: const EdgeInsets.only(bottom: 13),
      padding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 13,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(
          color: const Color(0xFFEAE7EE),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.035),
            blurRadius: 7,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: color.withOpacity(0.25),
                width: 1,
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              _getIconCharacter(type),
              style: TextStyle(
                fontFamily: 'MaterialIconsText',
                fontSize: 27,
                color: color,
                height: 1,
              ),
            ),
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  message,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF292631),
                  ),
                ),

                if (wheelLock) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: const [
                      Icon(
                        Icons.lock_outline_rounded,
                        size: 15,
                        color: Color(0xFFE53935),
                      ),
                      SizedBox(width: 5),
                      Text(
                        'Brakes Activated',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFE53935),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(width: 8),

          Text(
            time,
            style: const TextStyle(
              fontSize: 11,
              color: Color(0xFF88838F),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 65),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.notifications_none_rounded,
              size: 55,
              color: purple.withOpacity(0.45),
            ),
            const SizedBox(height: 12),
            const Text(
              'No notifications yet',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Color(0xFF88838F),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotificationsList(
      List<Map<String, dynamic>> notifications,
      ) {
    if (notifications.isEmpty) {
      return _buildEmptyState();
    }

    return ListView.builder(
      padding: const EdgeInsets.only(
        left: 16,
        right: 16,
        top: 12,
        bottom: 20,
      ),
      itemCount: notifications.length,
      itemBuilder: (context, index) {
        return _buildNotificationCard(notifications[index]);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return _buildEmptyState();
    }

    return StreamBuilder<DatabaseEvent>(
      stream: FirebaseDatabase.instance
          .ref('sensorNotifications')
          .onValue,
      builder: (context, notificationsSnapshot) {
        if (notificationsSnapshot.hasError) {
          return const Center(
            child: Text('Unable to load notifications'),
          );
        }

        if (!notificationsSnapshot.hasData) {
          return const Center(
            child: CircularProgressIndicator(
              color: purple,
            ),
          );
        }

        return StreamBuilder<DatabaseEvent>(
          stream: FirebaseDatabase.instance
              .ref('adminNotificationStates/${user.uid}')
              .onValue,
          builder: (context, statesSnapshot) {
            if (statesSnapshot.hasError) {
              return const Center(
                child: Text('Unable to load notification states'),
              );
            }

            if (!statesSnapshot.hasData) {
              return const Center(
                child: CircularProgressIndicator(
                  color: purple,
                ),
              );
            }

            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('children')
                  .snapshots(),
              builder: (context, childrenSnapshot) {
                if (childrenSnapshot.hasError) {
                  return const Center(
                    child: Text('Unable to load children'),
                  );
                }

                if (!childrenSnapshot.hasData) {
                  return const Center(
                    child: CircularProgressIndicator(
                      color: purple,
                    ),
                  );
                }

                final Map<String, String> childNames = {};

                for (final child in childrenSnapshot.data!.docs) {
                  childNames[child.id] =
                      child.data()['name']?.toString() ?? 'Child';
                }

                final dynamic rawNotifications =
                    notificationsSnapshot.data!.snapshot.value;

                final dynamic rawStates =
                    statesSnapshot.data!.snapshot.value;

                final Map<dynamic, dynamic> states =
                rawStates is Map ? rawStates : {};

                final List<Map<String, dynamic>> visibleNotifications = [];

                if (rawNotifications is Map) {
                  rawNotifications.forEach((childId, childData) {
                    if (childData is! Map) return;

                    childData.forEach((notificationId, notificationData) {
                      if (notificationData is! Map) return;

                      final String currentChildId =
                          notificationData['childId']?.toString() ??
                              childId.toString();

                      final String stateKey =
                          '${currentChildId}_$notificationId';

                      final dynamic state = states[stateKey];

                      if (state is Map && state['deleted'] == true) {
                        return;
                      }

                      final String type =
                          notificationData['type']
                              ?.toString()
                              .toLowerCase()
                              .trim() ??
                              '';

                      if (![
                        'identified',
                        'sleeping',
                        'obstacle',
                      ].contains(type)) {
                        return;
                      }

                      final Map<String, dynamic> notification =
                      Map<String, dynamic>.from(notificationData);

                      notification['type'] = type;
                      notification['childId'] = currentChildId;
                      notification['childName'] =
                          childNames[currentChildId] ?? 'Child';

                      visibleNotifications.add(notification);
                    });
                  });
                }

                visibleNotifications.sort((a, b) {
                  final int timeA =
                      (a['createdAt'] as num?)?.toInt() ?? 0;

                  final int timeB =
                      (b['createdAt'] as num?)?.toInt() ?? 0;

                  return timeB.compareTo(timeA);
                });

                return _buildNotificationsList(
                  visibleNotifications,
                );
              },
            );
          },
        );
      },
    );
  }
}
