
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';

import '../widgets/auth_widgets.dart';
import 'Login.dart';
import 'EmailVerification.dart';

class Signup extends StatefulWidget {
  const Signup({super.key});

  @override
  State<Signup> createState() => _SignupPageState();
}

class _SignupPageState extends State<Signup> {
  final _formKey = GlobalKey<FormState>();

  final _firstName = TextEditingController();
  final _lastName = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();
  final _connectionCode = TextEditingController();

  bool _hidePassword = true;
  bool _hideConfirmPassword = true;
  bool _isLoading = false;

  @override
  void dispose() {
    _firstName.dispose();
    _lastName.dispose();
    _email.dispose();
    _password.dispose();
    _confirmPassword.dispose();
    _connectionCode.dispose();
    super.dispose();
  }

  // ==========================================
  // CLEANUP AFTER FAILED ADMIN SIGNUP
  // ==========================================

  Future<bool> _rollbackAdminSignup({
    required User user,
    required String codeId,
    required DatabaseReference inviteRef,
    required DatabaseReference claimRef,
    required DatabaseReference accessRef,
  }) async {
    final uid = user.uid;

    try {
      // Check whether admin permissions were activated.
      final accessSnapshot = await accessRef.get();

      if (accessSnapshot.value == 'admin') {
        // Registration reached the final activation step.
        // Keep the account and invitation.
        return true;
      }

      // Release the Firestore admin code if it belongs to this user.
      try {
        final adminCodeRef = FirebaseFirestore.instance
            .collection('adminCodes')
            .doc(codeId);

        final codeSnapshot = await adminCodeRef.get();

        if (codeSnapshot.exists &&
            codeSnapshot.data()?['usedBy'] == uid) {
          await adminCodeRef.update({
            'isUsed': false,
            'usedBy': null,
          });
        }
      } catch (e) {
        debugPrint('Admin code cleanup error: $e');
      }

      // Delete the Firestore admin profile if it was created.
      try {
        await FirebaseFirestore.instance
            .collection('admins')
            .doc(uid)
            .delete();
      } catch (e) {
        debugPrint('Admin profile cleanup error: $e');
      }

      // Remove this invitation claim, if it belongs to this code.
      final claimSnapshot = await claimRef.get();

      if (claimSnapshot.exists && claimSnapshot.value == codeId) {
        await claimRef.remove();
      }

      // Release the invitation if it is still claimed by this user.
      final claimedByRef = inviteRef.child('claimedBy');
      final claimedBySnapshot = await claimedByRef.get();

      if (claimedBySnapshot.value == uid) {
        await claimedByRef.remove();
      }

      // Delete the newly created Authentication account.
      await user.delete();

      return false;
    } catch (e) {
      debugPrint('Admin rollback error: $e');
      return false;
    }
  }

  // ==========================================
  // CLEANUP AFTER FAILED SIGNUP
  // ==========================================

  Future<bool> _cleanupFailedSignup({
    required User? user,
    required String codeId,
    required DatabaseReference? inviteRef,
    required DatabaseReference? claimRef,
    required DatabaseReference? accessRef,
  }) async {
    if (user == null) return false;

    // Admin signup: release the invitation and clean up.
    if (inviteRef != null &&
        claimRef != null &&
        accessRef != null) {
      return await _rollbackAdminSignup(
        user: user,
        codeId: codeId,
        inviteRef: inviteRef,
        claimRef: claimRef,
        accessRef: accessRef,
      );
    }

    // Parent signup or failure before the admin flow.
    try {
      await user.delete();
    } catch (e) {
      debugPrint('Account cleanup error: $e');
    }

    return false;
  }

  // ==========================================
  // SIGNUP
  // ==========================================

  Future<void> _signup() async {
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) return;

    final password = _password.text;

    final isStrongPassword = password.length >= 8 &&
        RegExp(r'[A-Z]').hasMatch(password) &&
        RegExp(r'[a-z]').hasMatch(password) &&
        RegExp(r'[0-9]').hasMatch(password);

    if (!isStrongPassword) {
      showAuthError(context, 'Too weak password');
      return;
    }

    setState(() => _isLoading = true);

    User? newUser;
    bool batchCommitted = false;

    DatabaseReference? adminInviteRef;
    DatabaseReference? adminClaimRef;
    DatabaseReference? adminAccessRef;

    final codeId = _connectionCode.text.trim();

    try {
      final db = FirebaseFirestore.instance;

      final firstName = _firstName.text.trim();
      final lastName = _lastName.text.trim();
      final email = _email.text.trim();

      // Create Firebase Authentication account.
      final credential =
      await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      final user = credential.user;

      if (user == null) {
        throw Exception('Could not create account');
      }

      newUser = user;
      final uid = user.uid;

      final parentCodeRef =
      db.collection('connectionCodes').doc(codeId);

      DocumentSnapshot<Map<String, dynamic>>? parentCodeSnapshot;

      try {
        parentCodeSnapshot = await parentCodeRef.get();
      } on FirebaseException catch (e) {
        if (e.code != 'permission-denied') {
          rethrow;
        }
      }

      // ==========================================
      // PARENT SIGNUP
      // ==========================================

      if (parentCodeSnapshot != null &&
          parentCodeSnapshot.exists) {
        final codeData = parentCodeSnapshot.data()!;

        final childId = codeData['childId'] as String?;
        final isUsed = codeData['isUsed'] as bool?;
        final expiresAt = codeData['expiresAt'] as Timestamp?;

        if (childId == null ||
            childId.isEmpty ||
            isUsed != false ||
            expiresAt == null ||
            !expiresAt.toDate().isAfter(DateTime.now())) {
          throw Exception('Invalid or expired connection code');
        }

        final parentRef = db.collection('parents').doc(uid);
        final childRef = db.collection('children').doc(childId);

        final batch = db.batch();

        batch.set(parentRef, {
          'firstName': firstName,
          'lastName': lastName,
          'email': email,
          'createdAt': FieldValue.serverTimestamp(),
          'childIds': [childId],
          'connectionCodeId': codeId,
        });

        batch.update(childRef, {
          'parentIds': FieldValue.arrayUnion([uid]),
        });

        batch.update(parentCodeRef, {
          'isUsed': true,
          'usedBy': uid,
        });

        await batch.commit();
        batchCommitted = true;
      }

      // ==========================================
      // ADMIN SIGNUP
      // ==========================================

      else {
        final realtimeDatabase = FirebaseDatabase.instanceFor(
          app: Firebase.app(),
          databaseURL:
          'https://kidsentinel-dd697-default-rtdb.firebaseio.com',
        );

        // References used by the signup and rollback functions.
        adminInviteRef =
            realtimeDatabase.ref('adminInvites/$codeId');

        adminClaimRef =
            realtimeDatabase.ref('adminClaims/$uid');

        adminAccessRef =
            realtimeDatabase.ref('_access/$uid');

        final inviteRef = adminInviteRef!;

        // 1. Read invitation.
        final inviteSnapshot = await inviteRef.get();

        if (!inviteSnapshot.exists || inviteSnapshot.value == null) {
          throw Exception('Invalid invitation code');
        }

        final inviteData = Map<String, dynamic>.from(
          inviteSnapshot.value as Map,
        );

        final expiresAt =
        (inviteData['expiresAt'] as num?)?.toInt();

        final createdBy = inviteData['createdBy'] as String?;
        final claimedBy = inviteData['claimedBy'] as String?;

        if (createdBy == null ||
            createdBy.isEmpty ||
            expiresAt == null ||
            expiresAt <= DateTime.now().millisecondsSinceEpoch ||
            (claimedBy != null && claimedBy != uid)) {
          throw Exception('Invalid or expired admin code');
        }

        // 2. Claim invitation.
        if (claimedBy == null) {
          await inviteRef.child('claimedBy').set(uid);
        }

        // 3. Save invitation claim.
        final claimRef = adminClaimRef!;

        final claimSnapshot = await claimRef.get();

        if (claimSnapshot.exists) {
          if (claimSnapshot.value != codeId) {
            throw Exception(
              'Another admin invitation is already linked',
            );
          }
        } else {
          await claimRef.set(codeId);
        }

        // 4. Save admin information in Firestore.
        final adminRef = db.collection('admins').doc(uid);

        await adminRef.set({
          'name': '$firstName $lastName',
          'email': email,
          'role': 'admin',
          'createdAt': FieldValue.serverTimestamp(),
          'inviteCodeId': codeId,
        });

        // Update the admin invitation code in Firestore.
        final adminCodeRef =
        db.collection('adminCodes').doc(codeId);

        await adminCodeRef.update({
          'isUsed': true,
          'usedBy': uid,
        });

        // 5. Activate admin permissions.
        final accessRef = adminAccessRef!;

        final accessSnapshot = await accessRef.get();

        if (accessSnapshot.exists) {
          if (accessSnapshot.value != 'admin') {
            throw Exception('Invalid admin permissions');
          }
        } else {
          await accessRef.set('admin');
        }

        batchCommitted = true;
      }

      // ==========================================
      // EMAIL VERIFICATION
      // ==========================================

      await user.updateDisplayName('$firstName $lastName');
      await user.sendEmailVerification();

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => const EmailVerification(),
        ),
      );
    } on FirebaseAuthException catch (e) {
      if (newUser != null && !batchCommitted) {
        final adminActivated = await _cleanupFailedSignup(
          user: newUser,
          codeId: codeId,
          inviteRef: adminInviteRef,
          claimRef: adminClaimRef,
          accessRef: adminAccessRef,
        );

        if (adminActivated) {
          batchCommitted = true;
        }
      }

      if (!mounted) return;

      String message;

      if (batchCommitted) {
        message =
        'Account created, but email verification could not be sent. Please try again later.';
      } else {
        switch (e.code) {
          case 'email-already-in-use':
            message = 'The account already exists for that email';
            break;
          case 'invalid-email':
            message = 'Please enter a valid email';
            break;
          case 'weak-password':
            message = 'Too weak password';
            break;
          default:
            message = e.message ?? 'Could not create the account.';
        }
      }

      showAuthError(context, message);
    } on FirebaseException catch (e) {
      debugPrint('FIREBASE ERROR CODE: ${e.code}');
      debugPrint('FIREBASE ERROR MESSAGE: ${e.message}');

      if (newUser != null && !batchCommitted) {
        final adminActivated = await _cleanupFailedSignup(
          user: newUser,
          codeId: codeId,
          inviteRef: adminInviteRef,
          claimRef: adminClaimRef,
          accessRef: adminAccessRef,
        );

        if (adminActivated) {
          batchCommitted = true;
        }
      }

      if (!mounted) return;

      if (batchCommitted) {
        showAuthError(
          context,
          'Account created, but email verification could not be sent.',
        );
      } else if (e.code == 'permission-denied' ||
          e.code == 'not-found') {
        showAuthError(
          context,
          'Invalid or expired invitation code.',
        );
      } else {
        showAuthError(
          context,
          'Could not complete registration. Please try again.',
        );
      }
    } catch (e) {
      debugPrint('SIGNUP ERROR: $e');

      if (newUser != null && !batchCommitted) {
        final adminActivated = await _cleanupFailedSignup(
          user: newUser,
          codeId: codeId,
          inviteRef: adminInviteRef,
          claimRef: adminClaimRef,
          accessRef: adminAccessRef,
        );

        if (adminActivated) {
          batchCommitted = true;
        }
      }

      if (!mounted) return;

      if (batchCommitted) {
        showAuthError(
          context,
          'Account created, but email verification could not be sent.',
        );
      } else {
        final message = e.toString();

        if (message.contains('Invalid invitation code') ||
            message.contains('Invalid or expired')) {
          showAuthError(
            context,
            'Invalid or expired invitation code.',
          );
        } else if (message.contains('Another admin invitation')) {
          showAuthError(
            context,
            'This account already has another admin invitation.',
          );
        } else {
          showAuthError(
            context,
            'Something went wrong. Please try again.',
          );
        }
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  // ==========================================
  // UI
  // ==========================================

  @override
  Widget build(BuildContext context) {
    return AuthContainer(
      header: const AuthHeader(
        title: 'Sign up',
        subtitle: 'Enter your details to create an account',
        imagePath: 'assets/images/auth.png',
      ),
      child: Form(
        key: _formKey,
        child: Column(
          children: [
            AuthField(
              hint: 'First Name',
              controller: _firstName,
              validator: (value) =>
                  validateRequired(value, 'First name'),
            ),
            const SizedBox(height: 12),
            AuthField(
              hint: 'Last Name',
              controller: _lastName,
              validator: (value) =>
                  validateRequired(value, 'Last name'),
            ),
            const SizedBox(height: 12),
            AuthField(
              hint: 'Email address',
              icon: Icons.mail_outline,
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              validator: validateEmail,
            ),
            const SizedBox(height: 12),
            AuthField(
              hint: 'Connection Code',
              icon: Icons.vpn_key_outlined,
              controller: _connectionCode,
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Please enter the connection code';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            AuthField(
              hint: 'Password',
              icon: Icons.lock_outline,
              controller: _password,
              obscureText: _hidePassword,
              suffix: IconButton(
                onPressed: () {
                  setState(() {
                    _hidePassword = !_hidePassword;
                  });
                },
                icon: Icon(
                  _hidePassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              ),
              validator: validatePassword,
            ),
            const SizedBox(height: 12),
            AuthField(
              hint: 'Confirm password',
              icon: Icons.lock_outline,
              controller: _confirmPassword,
              obscureText: _hideConfirmPassword,
              suffix: IconButton(
                onPressed: () {
                  setState(() {
                    _hideConfirmPassword =
                    !_hideConfirmPassword;
                  });
                },
                icon: Icon(
                  _hideConfirmPassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              ),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Please confirm your password';
                }

                if (value != _password.text) {
                  return 'Passwords do not match';
                }

                return null;
              },
            ),
            const SizedBox(height: 18),
            AuthButton(
              text: _isLoading
                  ? 'Creating account...'
                  : 'Sign up',
              onPressed: _isLoading ? null : _signup,
            ),
            const SizedBox(height: 14),
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                const Text(
                  'Already have an account? ',
                  style: TextStyle(
                    color: Colors.blue,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                GestureDetector(
                  onTap: () {
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const Login(),
                      ),
                    );
                  },
                  child: const Text(
                    'Log in',
                    style: TextStyle(
                      color: purple,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
