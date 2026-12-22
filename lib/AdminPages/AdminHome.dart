
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';

import 'package:senior2/firebase_database_service.dart';

import 'Children.dart';
import 'ChildDetails.dart';
import 'Notifications.dart';
import 'Settings.dart' as admin_settings;

class AdminHome extends StatefulWidget {
  final int initialIndex;

  const AdminHome({
    super.key,
    this.initialIndex = 0,
  });

  @override
  State<AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends State<AdminHome> {
  static const Color purple = Color(0xFFAA6BD5);
  static const Color background = Color(0xFFF3F2F8);

  late int selectedIndex;

  final List<String> pageTitles = [
    'Home',
    'Children',
    'Notifications',
    'Settings',
  ];

  @override
  void initState() {
    super.initState();
    selectedIndex = widget.initialIndex.clamp(0, 3);
  }



  void _openChildDetails(String childId) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChildDetails(childId: childId),
      ),
    );
  }




  Future<void> _deleteAllNotifications() async {
    final admin = FirebaseAuth.instance.currentUser;

    if (admin == null) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Delete Notifications'),
          content: const Text(
            'Are you sure you want to delete all notifications?',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text(
                'Delete',
                style: TextStyle(color: Colors.red),
              ),
            ),
          ],
        );
      },
    );

    if (confirm != true) return;

    try {
      final notificationsRef =
      FirebaseDatabase.instance.ref('sensorNotifications');

      final snapshot = await notificationsRef.get();

      if (!mounted) return;

      if (snapshot.value is! Map) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('There are no notifications to delete.'),
          ),
        );
        return;
      }

      final rawNotifications = snapshot.value as Map;

      final adminStatesRef = FirebaseDatabase.instance
          .ref('adminNotificationStates')
          .child(admin.uid);

      final updates = <Future<void>>[];

      for (final childEntry in rawNotifications.entries) {
        final childId = childEntry.key.toString().trim();

        final childNotifications = childEntry.value;

        if (childNotifications is! Map) continue;

        for (final notificationEntry
        in childNotifications.entries) {
          final notificationId =
          notificationEntry.key.toString();

          final stateKey = '${childId}_$notificationId';

          updates.add(
            adminStatesRef.child(stateKey).set({
              'deleted': true,
            }),
          );
        }
      }

      if (updates.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('There are no notifications to delete.'),
          ),
        );
        return;
      }

      await Future.wait(updates);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('All notifications deleted successfully.'),
        ),
      );
    } catch (e) {
      debugPrint('DELETE ALL NOTIFICATIONS ERROR: $e');

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not delete notifications: $e'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            Expanded(child: _buildSelectedPage()),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomNavigation(),
    );
  }

  Widget _buildSelectedPage() {
    switch (selectedIndex) {
      case 0:
        return _buildHomeContent();
      case 1:
        return const Children();
      case 2:
        return const Notifications();
      case 3:
        return const admin_settings.Settings();
      default:
        return _buildHomeContent();
    }
  }

  Widget _buildHeader() {
    return Container(
      height: 48,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: purple,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        children: [
          if (selectedIndex != 0)
            IconButton(
              onPressed: () {
                setState(() {
                  selectedIndex = 0;
                });
              },
              icon: const Icon(
                Icons.arrow_back,
                color: Colors.white,
              ),
            )
          else
            const SizedBox(width: 48),

          Expanded(
            child: Center(
              child: Text(
                pageTitles[selectedIndex],
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),

          if (selectedIndex == 0)
            IconButton(
              onPressed: () {
                setState(() {
                  selectedIndex = 3;
                });
              },
              icon: const Icon(
                Icons.settings,
                color: Colors.white,
                size: 21,
              ),
            )
          else if (selectedIndex == 2)
            IconButton(
              onPressed: _deleteAllNotifications,
              icon: const Icon(
                Icons.delete_outline,
                color: Colors.black,
                size: 25,
              ),
              tooltip: 'Delete all notifications',
            )
          else
            const SizedBox(width: 48),
        ],
      ),
    );
  }


  Widget _buildHomeContent() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 20),
      child: Column(
        children: [
          _buildLastNotification(),
          const SizedBox(height: 25),
          _buildStatusCards(),
          const SizedBox(height: 25),
          _buildChildrenSection(),
        ],
      ),
    );
  }


  Widget _buildStatusCards() {
    return StreamBuilder<DatabaseEvent>(
      stream: FirebaseDatabaseService.database
          .ref('childStatus')
          .onValue,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _buildStatusCard(
            icon: Icons.warning_amber_rounded,
            color: Colors.red,
            title: 'Alerts: --',
          );
        }

        if (!snapshot.hasData) {
          return const Center(
            child: CircularProgressIndicator(color: purple),
          );
        }

        int alertsCount = 0;

        final childStatuses = snapshot.data!.snapshot.value;

        if (childStatuses is Map) {
          for (final childStatus in childStatuses.values) {
            if (childStatus is! Map) continue;

            if (childStatus['obstacleDetected'] == true) {
              alertsCount++;
            }
          }
        }

        return _buildStatusCard(
          icon: Icons.warning_amber_rounded,
          color: Colors.red,
          title: 'Alerts: $alertsCount',
        );
      },
    );
  }




  Widget _buildChildrenSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.15),
            blurRadius: 4,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Children',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                ),
              ),
              TextButton(
                onPressed: () {
                  setState(() {
                    selectedIndex = 1;
                  });
                },
                child: const Text(
                  'See all →',
                  style: TextStyle(
                    color: Colors.black,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('children')
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.all(20),
                  child: CircularProgressIndicator(color: purple),
                );
              }

              if (snapshot.hasError) {
                return const Padding(
                  padding: EdgeInsets.all(15),
                  child: Text(
                    'Error loading children',
                    style: TextStyle(
                      color: Colors.red,
                      fontSize: 12,
                    ),
                  ),
                );
              }

              final children = snapshot.data?.docs ?? [];

              if (children.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Icon(
                        Icons.child_care,
                        size: 45,
                        color: Colors.grey,
                      ),
                      SizedBox(height: 8),
                      Text(
                        'No children registered yet',
                        style: TextStyle(
                          color: Colors.grey,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                );
              }

              final displayedChildren = children.take(4).toList();

              return Column(
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Total Children: ${children.length}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.grey,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: displayedChildren.map((doc) {
                      final data = doc.data();

                      return SizedBox(
                        width: 125,
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () {
                              _openChildDetails(doc.id);
                            },
                            child: _buildLiveChildCard(
                              childId: doc.id,
                              name: data['name']?.toString() ?? 'Unknown',
                              image: data['photoUrl']?.toString() ?? '',
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              );
            },
          ),

          const SizedBox(height: 10),
        ],
      ),
    );
  }


  Widget _buildLiveChildCard({
    required String childId,
    required String name,
    required String image,
  }) {
    return StreamBuilder<DatabaseEvent>(
      stream: FirebaseDatabaseService.database
          .ref('childStatus/$childId')
          .onValue,
      builder: (context, snapshot) {
        String status = '-';

        if (snapshot.hasData && !snapshot.hasError) {
          final value = snapshot.data!.snapshot.value;

          if (value is Map) {
            final identified = value['identified'] == true;

            if (identified) {
              status = value['status']?.toString() ?? '-';
            }
          }
        }

        return _buildChildCard(
          name: name,
          image: image,
          status: status,
        );
      },
    );
  }


  Widget _buildLastNotification() {
    return StreamBuilder<DatabaseEvent>(
      stream: FirebaseDatabase.instance
          .ref('sensorNotifications')
          .onValue,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _lastNotificationCard(
            'Could not load notifications',
            '',
          );
        }

        if (!snapshot.hasData) {
          return _lastNotificationCard(
            'Loading notifications...',
            '',
          );
        }

        final rawNotifications = snapshot.data!.snapshot.value;

        if (rawNotifications is! Map) {
          return _lastNotificationCard(
            'Notifications will appear here',
            '',
          );
        }

        final allNotifications = <Map<String, dynamic>>[];

        for (final childEntry in rawNotifications.entries) {
          final childId = childEntry.key.toString().trim();

          final childNotifications = childEntry.value;

          if (childNotifications is! Map) continue;

          for (final notificationEntry
          in childNotifications.entries) {
            final data = notificationEntry.value;

            if (data is! Map) continue;

            final createdAt = data['createdAt'];

            final timestamp = createdAt is num
                ? createdAt.toInt()
                : int.tryParse(createdAt.toString()) ?? 0;

            allNotifications.add({
              'childId': childId,
              'data': data,
              'timestamp': timestamp,
            });
          }
        }

        if (allNotifications.isEmpty) {
          return _lastNotificationCard(
            'Notifications will appear here',
            '',
          );
        }

        allNotifications.sort((a, b) {
          return (b['timestamp'] as int)
              .compareTo(a['timestamp'] as int);
        });

        final latest = allNotifications.first;
        final data = latest['data'] as Map;

        final type = data['type']?.toString() ?? '';
        final childId = latest['childId'].toString();

        String message;

        switch (type) {
          case 'identified':
            message = '${data['message'] ?? 'Child identified successfully'}';
            break;

          case 'sleeping':
            message = '${data['message'] ?? 'Child is sleeping'}';
            break;

          case 'obstacle':
            message = data['wheelLock'] == true
                ? 'Obstacle detected - Brakes Activated'
                : 'Obstacle detected';
            break;

          default:
            message = data['message']?.toString() ??
                'New notification';
        }

        final childrenRef = FirebaseFirestore.instance
            .collection('children')
            .doc(childId);

        return FutureBuilder<DocumentSnapshot>(
          future: childrenRef.get(),
          builder: (context, childSnapshot) {
            String childName = 'Child';

            if (childSnapshot.hasData &&
                childSnapshot.data!.exists) {
              final childData =
              childSnapshot.data!.data() as Map<String, dynamic>;

              childName =
                  childData['name']?.toString() ?? 'Child';
            }

            final displayMessage = message.contains(childName)
                ? message
                : '$childName - $message';

            final timestamp = latest['timestamp'] as int;

            String timeText = '';

            if (timestamp > 0) {
              final dateTime =
              DateTime.fromMillisecondsSinceEpoch(timestamp)
                  .toLocal();

              final hour = dateTime.hour.toString().padLeft(2, '0');
              final minute =
              dateTime.minute.toString().padLeft(2, '0');

              timeText = '$hour:$minute';
            }

            return _lastNotificationCard(
              displayMessage,
              timeText,
            );
          },
        );
      },
    );
  }


  Widget _lastNotificationCard(String message, String time) {
    return Container(
      width: double.infinity,
      height: 140,
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          const Icon(
            Icons.notifications_none,
            color: Color(0xFFB5C900),
            size: 38,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Last notification',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  message,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
          if (time.isNotEmpty) ...[
            const SizedBox(width: 10),
            Text(
              time,
              style: const TextStyle(
                fontSize: 12,
                color: Colors.grey,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStatusCard({
    required IconData icon,
    required Color color,
    required String title,
  }) {
    return Container(
      width: double.infinity,
      height: 140,
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          Icon(
            icon,
            color: color,
            size: 38,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }



  Widget _buildChildCard({
    required String name,
    required String image,
    required String status,
  }) {
    final lowerStatus = status.toLowerCase();

    final Color statusColor = status == '-'
        ? Colors.grey
        : lowerStatus == 'awake'
        ? Colors.green
        : lowerStatus == 'sleeping' || lowerStatus == 'asleep'
        ? Colors.orange
        : Colors.grey;

    return Container(
      height: 140,
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F3F3),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.15),
            blurRadius: 3,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircleAvatar(
            radius: 34,
            backgroundColor: const Color(0xFFE8C8F5),
            child: ClipOval(
              child: image.isEmpty
                  ? const Icon(
                Icons.child_care,
                size: 38,
                color: purple,
              )
                  : image.startsWith('assets/')
                  ? Image.asset(
                image,
                width: 68,
                height: 68,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return const Icon(
                    Icons.child_care,
                    size: 38,
                    color: purple,
                  );
                },
              )
                  : Image.network(
                image,
                width: 68,
                height: 68,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return const Icon(
                    Icons.child_care,
                    size: 38,
                    color: purple,
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 5),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 3),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.circle,
                color: statusColor,
                size: 10,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  status,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.grey,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBottomNavigation() {
    final items = [
      Icons.home_outlined,
      Icons.people_outline,
      Icons.notifications_none,
      Icons.settings_outlined,
    ];

    return Container(
      color: Colors.white,
      child: SafeArea(
        top: false,
        child: Row(
          children: List.generate(items.length, (index) {
            final isSelected = selectedIndex == index;

            return Expanded(
              child: GestureDetector(
                onTap: () {
                  setState(() {
                    selectedIndex = index;
                  });
                },
                child: Container(
                  height: 65,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? const Color(0xFFF0E1F8)
                        : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        items[index],
                        color: purple,
                        size: 21,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        pageTitles[index],
                        style: const TextStyle(
                          color: purple,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
  

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.15),
          blurRadius: 4,
          offset: const Offset(0, 3),
        ),
      ],
    );
  }
}
