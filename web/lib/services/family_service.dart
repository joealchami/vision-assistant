import 'package:cloud_firestore/cloud_firestore.dart';

import 'web_auth.dart';

/// An invite the owner sent: invites/{ownerUid}_{email}.
class Invite {
  const Invite({required this.id, required this.ownerUid, required this.ownerName, required this.email});

  final String id;
  final String ownerUid;
  final String ownerName;
  final String email;

  factory Invite.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return Invite(
      id: doc.id,
      ownerUid: d['ownerUid'] as String? ?? '',
      ownerName: d['ownerName'] as String? ?? 'Someone',
      email: d['email'] as String? ?? '',
    );
  }
}

/// A family member who accepted: access/{ownerUid}_{memberUid}.
class Access {
  const Access({
    required this.id,
    required this.ownerUid,
    required this.ownerName,
    required this.memberUid,
    required this.memberEmail,
    required this.memberName,
  });

  final String id;
  final String ownerUid;
  final String ownerName;
  final String memberUid;
  final String memberEmail;
  final String memberName;

  factory Access.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return Access(
      id: doc.id,
      ownerUid: d['ownerUid'] as String? ?? '',
      ownerName: d['ownerName'] as String? ?? 'Someone',
      memberUid: d['memberUid'] as String? ?? '',
      memberEmail: d['memberEmail'] as String? ?? '',
      memberName: d['memberName'] as String? ?? '',
    );
  }
}

/// Family access (step 6.5). No server and no email sending (free Spark plan):
///   1. The owner invites an email           -> invites/{ownerUid}_{email}
///   2. The owner tells that person to open the dashboard and sign in with that email.
///   3. They see the invite and accept         -> access/{ownerUid}_{memberUid}
///      (the invite is removed at the same time)
///   4. They can now READ the owner's sessions (docs/firestore.rules v2).
class FamilyService {
  FamilyService._();

  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static CollectionReference<Map<String, dynamic>> get _invites => _db.collection('invites');
  static CollectionReference<Map<String, dynamic>> get _access => _db.collection('access');

  static String normalize(String email) => email.trim().toLowerCase();

  // ------------------------------------------------------------ owner side

  /// Returns null when it worked, or a message to show.
  static Future<String?> invite({required String email, required String ownerName}) async {
    final user = WebAuth.currentUser;
    if (user == null) return 'Sign in first.';
    final clean = normalize(email);
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(clean)) return 'This email address is not valid.';
    if (clean == normalize(user.email ?? '')) return 'This is your own email.';
    try {
      await _invites.doc('${user.uid}_$clean').set({
        'ownerUid': user.uid,
        'ownerName': ownerName,
        'email': clean,
        'createdAt': FieldValue.serverTimestamp(),
      });
      return null;
    } catch (e) {
      return 'Invite not sent: $e';
    }
  }

  static Stream<List<Invite>> invitesSentBy(String ownerUid) => _invites
      .where('ownerUid', isEqualTo: ownerUid)
      .snapshots()
      .map((q) => [for (final d in q.docs) Invite.fromDoc(d)]);

  static Stream<List<Access>> membersOf(String ownerUid) => _access
      .where('ownerUid', isEqualTo: ownerUid)
      .snapshots()
      .map((q) => [for (final d in q.docs) Access.fromDoc(d)]);

  static Future<void> cancelInvite(String inviteId) => _invites.doc(inviteId).delete();

  /// The owner removes a member, or a member leaves: the access is deleted.
  static Future<void> removeAccess(String accessId) => _access.doc(accessId).delete();

  // ------------------------------------------------------------ family member side (step 6.5b)

  /// Invites sent to my (verified) email.
  static Stream<List<Invite>> invitesFor(String email) => _invites
      .where('email', isEqualTo: normalize(email))
      .snapshots()
      .map((q) => [for (final d in q.docs) Invite.fromDoc(d)]);

  /// The accounts I can view as family.
  static Stream<List<Access>> accessOf(String memberUid) => _access
      .where('memberUid', isEqualTo: memberUid)
      .snapshots()
      .map((q) => [for (final d in q.docs) Access.fromDoc(d)]);

  /// Accept: create my access and remove the invite, in one go.
  static Future<String?> accept(Invite invite) async {
    final user = WebAuth.currentUser;
    if (user == null) return 'Sign in first.';
    final batch = _db.batch()
      ..set(_access.doc('${invite.ownerUid}_${user.uid}'), {
        'ownerUid': invite.ownerUid,
        'ownerName': invite.ownerName,
        'memberUid': user.uid,
        'memberEmail': normalize(user.email ?? ''),
        'memberName': user.displayName ?? user.email ?? '',
        'since': FieldValue.serverTimestamp(),
      })
      ..delete(_invites.doc(invite.id));
    try {
      await batch.commit();
      return null;
    } catch (e) {
      return 'Could not accept: $e';
    }
  }

  static Future<void> decline(Invite invite) => _invites.doc(invite.id).delete();
}
