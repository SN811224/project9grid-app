import 'package:supabase_flutter/supabase_flutter.dart';

class Repo {
  // Use a deterministic window when an account has more than one page.
  static Future<List<Map<String, dynamic>>> pages(
    Future<List<Map<String, dynamic>>> Function(int, int) page, {
    int size = 500,
  }) async {
    final rows = <Map<String, dynamic>>[];
    for (int offset = 0; ; offset += size) {
      final batch = await page(offset, offset + size - 1);
      rows.addAll(batch);
      if (batch.length < size) return rows;
    }
  }

  Future<List<Map<String, dynamic>>> summaryRows(String table, String fields) {
    final owner = uid;
    return pages(
      (first, last) => client
          .from(table)
          .select(fields)
          .eq('user_id', owner)
          .order('created_at', ascending: false)
          .order('id')
          .range(first, last),
    );
  }

  Future<List<List<Map<String, dynamic>>>> contactRows(int group) async {
    final (parent, child, foreign, stamp, fields) = switch (group) {
      0 => (
        'customers',
        'follow_logs',
        'customer_id',
        'contacted_at',
        'contacted_at,created_at',
      ),
      1 => (
        'prospects',
        'engagement_logs',
        'prospect_id',
        'engaged_at',
        'engaged_on,engaged_at',
      ),
      2 => (
        'recruitments',
        'recruitment_logs',
        'recruitment_id',
        'recruited_on',
        'recruited_on',
      ),
      _ => throw ArgumentError.value(group),
    };
    final owner = uid;
    final rows = await pages(
      (first, last) => client
          .from(parent)
          .select('*,$child($fields)')
          .eq('user_id', owner)
          .eq('$child.user_id', owner)
          .order('created_at', ascending: false)
          .order('id')
          .order(stamp, ascending: false, referencedTable: child)
          .limit(1, referencedTable: child)
          .range(first, last),
    );
    return splitDates(rows, child, foreign);
  }

  static List<List<Map<String, dynamic>>> splitDates(
    List<Map<String, dynamic>> rows,
    String child,
    String foreign,
  ) {
    final dates = <Map<String, dynamic>>[];
    for (final row in rows) {
      final records = row.remove(child) as List?;
      if (records != null && records.isNotEmpty) {
        dates.add({
          ...Map<String, dynamic>.from(records.first as Map),
          foreign: row['id'],
        });
      }
    }
    return [rows, dates];
  }

  static int changes = 0;
  Future<List<Map<String, dynamic>>> dates(
    String table,
    String columns,
  ) async => await client.from(table).select(columns).eq('user_id', uid);

  Future<List<Map<String, dynamic>>> customerPolicies(String id) async =>
      await client
          .from('policies')
          .select('*,policy_riders(*)')
          .eq('user_id', uid)
          .eq('customer_id', id)
          .order('created_at', ascending: false);

  SupabaseClient get client => Supabase.instance.client;

  String get uid {
    final value = client.auth.currentUser?.id;
    if (value == null) throw StateError('尚未登入');
    return value;
  }

  Future<List<Map<String, dynamic>>> list(
    String table, {
    String columns = '*',
  }) async {
    final rows = await client
        .from(table)
        .select(columns)
        .eq('user_id', uid)
        .order('created_at', ascending: false);
    return (rows as List).cast<Map<String, dynamic>>();
  }

  Future<void> insert(String table, Map<String, dynamic> values) async {
    await client.from(table).insert({'user_id': uid, ...values});
    changes++;
  }

  Future<Map<String, dynamic>> insertReturning(
    String table,
    Map<String, dynamic> values,
  ) async {
    final row = await client
        .from(table)
        .insert({'user_id': uid, ...values})
        .select()
        .single();
    changes++;
    return Map<String, dynamic>.from(row);
  }

  Future<List<Map<String, dynamic>>> recruitmentLogs(
    String recruitmentId,
  ) async {
    final rows = await client
        .from('recruitment_logs')
        .select()
        .eq('user_id', uid)
        .eq('recruitment_id', recruitmentId)
        .order('recruited_on', ascending: false);
    return (rows as List).cast<Map<String, dynamic>>();
  }

  Future<List<Map<String, dynamic>>> engagementLogs(String prospectId) async {
    final owner = uid;
    return pages(
      (first, last) => client
          .from('engagement_logs')
          .select()
          .eq('user_id', owner)
          .eq('prospect_id', prospectId)
          .order('created_at', ascending: false)
          .order('id')
          .range(first, last),
    );
  }

  Future<Map<String, dynamic>?> prospectBySourceContact(
    String contactId,
  ) async {
    final rows = await client
        .from('prospects')
        .select()
        .eq('user_id', uid)
        .eq('source_contact_id', contactId)
        .limit(1);
    final list = (rows as List).cast<Map<String, dynamic>>();
    return list.isEmpty ? null : list.first;
  }

  Future<List<Map<String, dynamic>>> policyRiders(String policyId) async {
    final rows = await client
        .from('policy_riders')
        .select()
        .eq('user_id', uid)
        .eq('policy_id', policyId)
        .order('created_at', ascending: true);
    return (rows as List).cast<Map<String, dynamic>>();
  }

  Future<void> replacePolicyRiders(
    String policyId,
    List<Map<String, dynamic>> riders,
  ) async {
    await client
        .from('policy_riders')
        .delete()
        .eq('user_id', uid)
        .eq('policy_id', policyId);
    if (riders.isEmpty) return;
    await client
        .from('policy_riders')
        .insert(
          riders
              .map((e) => {'user_id': uid, 'policy_id': policyId, ...e})
              .toList(),
        );
  }

  Future<void> update(
    String table,
    String id,
    Map<String, dynamic> values,
  ) async {
    await client.from(table).update(values).eq('id', id).eq('user_id', uid);
    changes++;
  }

  Future<void> remove(String table, String id) async {
    await client.from(table).delete().eq('id', id).eq('user_id', uid);
    changes++;
  }

  Future<List<Map<String, dynamic>>> policies() async {
    final rows = await client
        .from('policies')
        .select('*, customers(name)')
        .eq('user_id', uid)
        .order('created_at', ascending: false);
    return (rows as List).cast<Map<String, dynamic>>();
  }

  Future<List<Map<String, dynamic>>> followLogs(String customerId) async {
    final rows = await client
        .from('follow_logs')
        .select()
        .eq('user_id', uid)
        .eq('customer_id', customerId)
        .order('contacted_at', ascending: false);
    return (rows as List).cast<Map<String, dynamic>>();
  }

  Future<Map<String, int>> counts() async {
    final customers = await list('customers');
    final contacts = await list('contacts');
    final prospects = await list('prospects');
    List<Map<String, dynamic>> recruitments = [];
    try {
      recruitments = await list('recruitments');
    } catch (_) {}
    return {
      'customers': customers.length,
      'contacts': contacts.length,
      'prospects': prospects.where((e) => e['status'] != '已轉客戶').length,
      'recruitments': recruitments.length,
    };
  }
}
