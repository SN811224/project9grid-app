import '../../core/money.dart';
import '../../core/preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const giftProspectStages = ['待成交', '經營中', '未聯絡'];

// Group once on load. Keep the original name order within each stage.
List<Map<String, dynamic>> orderedGiftProspects(List<Map<String, dynamic>> rows) {
  final groups = {for (final stage in giftProspectStages) stage: <Map<String, dynamic>>[]};
  final other = <Map<String, dynamic>>[];
  for (final row in rows) {
    final stage = (row['status'] ?? '經營中').toString().trim();
    (groups[stage.isEmpty ? '經營中' : stage] ?? other).add(row);
  }
  return [
    for (final stage in giftProspectStages) ...[
      if (stage == '未聯絡') ...other,
      ...groups[stage]!,
    ],
  ];
}

class FamilyGiftSummary {
  const FamilyGiftSummary({
    required this.familyId,
    required this.familyName,
    required this.tierName,
    this.pendingRate=false,
    required this.annualPremium,
    required this.lumpSumTotal,
    required this.memberCount,
    required this.memberNames,
    required this.memberIds,
    required this.primaryCustomerId,
    required this.primaryRecipient,
    required this.giftQuantity,
  });

  final String familyId;
  final String familyName;
  final String tierName;
  final bool pendingRate;
  final double annualPremium;
  final double lumpSumTotal;

  final int memberCount;
  final List<String> memberNames;
  final List<String> memberIds;

  final String primaryCustomerId;
  final String primaryRecipient;

  final int giftQuantity;
}

class GiftDeliveryRecord {
  const GiftDeliveryRecord({
    required this.personType,
    required this.personId,
    required this.delivered,
    this.deliveredAt,
  });

  final String personType;
  final String personId;
  final bool delivered;
  final DateTime? deliveredAt;

  factory GiftDeliveryRecord.fromMap(Map<String, dynamic> row) {
    final rawDate = row['delivered_at']?.toString();

    return GiftDeliveryRecord(
      personType: row['person_type']?.toString() ?? '',
      personId: row['person_id']?.toString() ?? '',
      delivered: row['delivered'] == true,
      deliveredAt: rawDate == null || rawDate.isEmpty
          ? null
          : DateTime.tryParse(rawDate),
    );
  }
}

class GiftRepository {
  final SupabaseClient client = Supabase.instance.client;

  String get uid {
    final user = client.auth.currentUser;
    if (user == null) {
      throw StateError('尚未登入');
    }
    return user.id;
  }

  double _number(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  double _annualized(double amount, String frequency) {
    switch (frequency) {
      case '半年繳':
        return amount * 2;
      case '季繳':
        return amount * 4;
      case '月繳':
        return amount * 12;
      case '躉繳':
        return 0;
      default:
        return amount;
    }
  }

  Future<Map<String, GiftDeliveryRecord>> giftDeliveryRecords(
    String personType,
  ) async {
    final rows = await client
        .from('gift_delivery_records')
        .select('person_type,person_id,delivered,delivered_at')
        .eq('user_id', uid)
        .eq('person_type', personType);

    final result = <String, GiftDeliveryRecord>{};

    for (final raw in rows as List) {
      final row = Map<String, dynamic>.from(raw as Map);
      final record = GiftDeliveryRecord.fromMap(row);

      if (record.personId.isNotEmpty) {
        result[record.personId] = record;
      }
    }

    return result;
  }

  Future<void> setGiftDelivered({
    required String personType,
    required String personId,
    required bool delivered,
  }) async {
    await client.from('gift_delivery_records').upsert(
      {
        'user_id': uid,
        'person_type': personType,
        'person_id': personId,
        'delivered': delivered,
        'delivered_at': delivered ? DateTime.now().toIso8601String() : null,
        'updated_at': DateTime.now().toIso8601String(),
      },
      onConflict: 'user_id,person_type,person_id',
    );
  }

  Future<void> resetGiftDeliveries(String personType) async {
    await client
        .from('gift_delivery_records')
        .update({
          'delivered': false,
          'delivered_at': null,
          'updated_at': DateTime.now().toIso8601String(),
        })
        .eq('user_id', uid)
        .eq('person_type', personType);
  }

  Future<List<Map<String, dynamic>>> customers() async {
    final rows = await client
        .from('customers')
        .select('id,name')
        .eq('user_id', uid)
        .order('name');

    return (rows as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  Future<Set<String>> assignedCustomerIds({
    String? excludingFamilyId,
  }) async {
    final rows =
        await client.from('family_members').select('family_id,customer_id');

    final result = <String>{};

    for (final raw in rows as List) {
      final row = Map<String, dynamic>.from(raw as Map);

      if (excludingFamilyId != null &&
          row['family_id']?.toString() == excludingFamilyId) {
        continue;
      }

      final id = row['customer_id']?.toString() ?? '';

      if (id.isNotEmpty) {
        result.add(id);
      }
    }

    return result;
  }

  Future<void> saveFamily({
    String? familyId,
    required String familyName,
    required List<String> customerIds,
    required String primaryCustomerId,
    int giftQuantity = 1,
  }) async {
    if (familyName.trim().isEmpty) {
      throw ArgumentError('請輸入家庭名稱');
    }

    if (customerIds.isEmpty) {
      throw ArgumentError('至少選擇一位家庭成員');
    }

    if (!customerIds.contains(primaryCustomerId)) {
      throw ArgumentError('主要收禮人必須是家庭成員');
    }

    String id;

    if (familyId == null) {
      final created = await client
          .from('families')
          .insert({
            'user_id': uid,
            'family_name': familyName.trim(),
            'primary_customer_id': primaryCustomerId,
            'gift_quantity': giftQuantity,
          })
          .select('id')
          .single();

      id = created['id'].toString();
    } else {
      id = familyId;

      await client
          .from('families')
          .update({
            'family_name': familyName.trim(),
            'primary_customer_id': primaryCustomerId,
            'gift_quantity': giftQuantity,
          })
          .eq('id', familyId)
          .eq('user_id', uid);

      await client.from('family_members').delete().eq('family_id', familyId);
    }

    await client.from('family_members').insert(
          customerIds
              .map(
                (customerId) => {
                  'family_id': id,
                  'customer_id': customerId,
                },
              )
              .toList(),
        );
  }

  Future<List<FamilyGiftSummary>> familySummaries() async {
    final data=await Future.wait<List<Map<String,dynamic>>>([
      client.from('families').select('*,family_members(customer_id)').eq('user_id',uid).order('created_at'),
      client.from('customers').select('id,name').eq('user_id',uid),
      client.from('policies').select('id,customer_id,insurer,policy_status,payment_frequency,payment_method,premium_amount,annual_premium,currency_code,exchange_rate,annual_premium_twd,lump_sum_twd,policy_riders(policy_id,coverage_amount,pricing_spec,payment_frequency,premium_amount,annual_premium,annual_premium_twd,lump_sum_twd)').eq('user_id',uid),
    ]);
    final families=data[0];
    final customers={for(final c in data[1]) c['id'].toString():c['name']?.toString()??'未命名'};
    final byCustomer=<String,List<Map<String,dynamic>>>{};
    for(final p in data[2]){
      if((p['insurer']??'').toString().contains('安聯')){
        byCustomer.putIfAbsent(p['customer_id'].toString(),()=>[]).add(p);
      }
    }
    final summaries = <FamilyGiftSummary>[];

    for (final family in families) {
      final familyId = family['id'].toString();

      final familyMemberIds=(family['family_members'] as List).map((m)=>m['customer_id'].toString()).toSet().toList();
      final memberNames=familyMemberIds.map((id)=>customers[id]??'未命名').toList();
      final policies=familyMemberIds.expand<Map<String,dynamic>>((id)=>byCustomer[id]??<Map<String,dynamic>>[]).toList();
      final sums=totals(policies,policies.expand((p)=>(p['policy_riders'] as List).cast<Map<String,dynamic>>()));
      final annualPremium=sums.$1,lumpSumTotal=sums.$2;
      final primaryId = family['primary_customer_id']?.toString() ?? '';

      summaries.add(
        FamilyGiftSummary(
          familyId: familyId,
          familyName: family['family_name']?.toString() ?? '未命名家庭',
          pendingRate:policies.expand((p)=>(p['policy_riders'] as List).cast<Map<String,dynamic>>()).any(needsRate),
          tierName: Preferences.tier(annualPremium, lumpSumTotal),
          annualPremium: annualPremium,
          lumpSumTotal: lumpSumTotal,
          memberCount: familyMemberIds.length,
          memberNames: memberNames,
          memberIds: familyMemberIds,
          primaryCustomerId: primaryId,
          primaryRecipient: customers[primaryId] ?? '未指定',
          giftQuantity: int.tryParse(
                family['gift_quantity']?.toString() ?? '',
              ) ??
              1,
        ),
      );
    }

    int familyTierRank(String tier) {
      switch (tier) {
        case '黑鑽級':
          return 4;
        case '白金級':
          return 3;
        case '金級':
          return 2;
        case '銀級':
        default:
          return 1;
      }
    }

    summaries.sort((a, b) {
      final tierCompare =
          familyTierRank(b.tierName).compareTo(familyTierRank(a.tierName));

      if (tierCompare != 0) return tierCompare;

      final annualCompare = b.annualPremium.compareTo(a.annualPremium);

      if (annualCompare != 0) return annualCompare;

      return b.lumpSumTotal.compareTo(a.lumpSumTotal);
    });

    return summaries;
  }
}

extension GiftDeliveryRepository on GiftRepository {
  /// 客戶送禮名單
  Future<List<Map<String, dynamic>>> customerGiftRecipients() async {
    final familyList = await familySummaries();

    int tierRank(String tier) {
      switch (tier) {
        case '黑鑽級':
          return 4;
        case '白金級':
          return 3;
        case '金級':
          return 2;
        case '銀級':
        default:
          return 1;
      }
    }

    familyList.sort((a, b) {
      final tierCompare = tierRank(b.tierName).compareTo(tierRank(a.tierName));

      if (tierCompare != 0) return tierCompare;

      final annualCompare = b.annualPremium.compareTo(a.annualPremium);

      if (annualCompare != 0) return annualCompare;

      return b.lumpSumTotal.compareTo(a.lumpSumTotal);
    });

    return familyList
        .map(
          (family) => <String, dynamic>{
            'person_type': 'customer',
            'person_id': family.familyId,
            'name': family.familyName,
            'tier_name': family.tierName,
            'annual_premium': family.annualPremium,
            'lump_sum_total': family.lumpSumTotal,
            'member_count': family.memberCount,
            'primary_recipient': family.primaryRecipient,
            'gift_quantity': family.giftQuantity,
          },
        )
        .toList();
  }

  /// 經營送禮名單
  /// 排除已轉客戶，避免和正式客戶名單重複。
  Future<List<Map<String, dynamic>>> prospectGiftRecipients() async {
    final rows = await client
        .from('prospects')
        .select('id,name,status')
        .eq('user_id', uid)
        .order('name');

    final result = <Map<String, dynamic>>[];

    for (final raw in rows as List) {
      final row = Map<String, dynamic>.from(raw as Map);

      final id = row['id']?.toString() ?? '';
      if (id.isEmpty) continue;

      final status = row['status']?.toString().trim() ?? '';

      if (status == '已成交' || status == '已轉客戶') {
        continue;
      }

      result.add({
        'person_type': 'prospect',
        'person_id': id,
        'name': row['name']?.toString() ?? '未命名',
        'status': status.isEmpty ? '經營中' : status,
      });
    }

    return orderedGiftProspects(result);
  }

  /// 讀取目前送禮勾選紀錄
  Future<Map<String, GiftDeliveryRecord>> giftDeliveryMap(
    String personType,
  ) async {
    final rows = await client
        .from('gift_delivery_records')
        .select()
        .eq('user_id', uid)
        .eq('person_type', personType);

    final result = <String, GiftDeliveryRecord>{};

    for (final raw in rows as List) {
      final row = Map<String, dynamic>.from(raw as Map);
      final record = GiftDeliveryRecord.fromMap(row);

      if (record.personId.isNotEmpty) {
        result[record.personId] = record;
      }
    }

    return result;
  }
}
