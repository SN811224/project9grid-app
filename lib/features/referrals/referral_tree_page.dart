import '../../core/preferences.dart';
import 'package:flutter/material.dart';
import '../../core/utils/text_utils.dart';
import '../../core/data/repo.dart';

class ReferralTreePage extends StatefulWidget {
  const ReferralTreePage({super.key, required this.rootCustomer});
  final Map<String, dynamic> rootCustomer;

  @override
  State<ReferralTreePage> createState() => _ReferralTreePageState();
}

class _ReferralTreePageState extends State<ReferralTreePage> {
  final repo = Repo();
  final search = TextEditingController();

  final people = <String, Map<String, dynamic>>{};
  final contactsByParent = <String, List<Map<String, dynamic>>>{};
  final childrenByParent = <String, List<Map<String, dynamic>>>{};
  bool loading = true;
  bool expandAll = false;
  Map<String, dynamic>? displayRoot;
  final Set<String> opened = {};
  final Set<String> collapsed = <String>{};

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Map<String, dynamic>? byId(String? id) => people[id];

  Future<void> load() async {
    final data = await Future.wait([repo.list('customers'),repo.list('contacts'),repo.list('prospects')]);
    if (!mounted) return;
    final sold = <String,String>{
      for (final p in data[2])
        if (p['converted_customer_id'] != null) textOf(p['id']):textOf(p['converted_customer_id']),
      for (final c in data[0])
        if (c['source_prospect_id'] != null) textOf(c['source_prospect_id']):textOf(c['id']),
    };
    String nodeId(dynamic id) => sold[id] ?? 'p:$id';
    final parents = <String,String>{};
    final linked = <String,String>{};
    for (final p in data[2]) {
      final id = nodeId(p['id']);
      if (p['source_contact_id'] != null) linked[textOf(p['source_contact_id'])] = id;
      if (p['referred_by_prospect_id'] != null) {
        parents[id] = nodeId(p['referred_by_prospect_id']);
      } else if (p['source_customer_id'] != null && p['source_contact_id'] != null) {
        parents[id] = textOf(p['source_customer_id']);
      }
    }
    final customers = <Map<String, dynamic>>[
      for (final c in data[0])
        {...c, 'referred_by_customer_id': c['referred_by_customer_id'] ?? parents[c['id']]},
      for (final p in data[2])
        if (!sold.containsKey(p['id']))
          {...p, 'id':nodeId(p['id']), '_active':true, 'referred_by_customer_id':parents[nodeId(p['id'])]},
    ];
    final contacts = <Map<String, dynamic>>[
      for (final c in data[1])
        {...c,'converted_customer_id': c['converted_customer_id'] ?? linked[c['id']]},
      for (final p in data[2])
        if (p['referred_by_prospect_id'] != null && p['source_contact_id'] == null)
          {...p, 'customer_id':nodeId(p['referred_by_prospect_id']),
            'converted_customer_id':nodeId(p['id']), 'category':p['source_category']},
    ];
    people.clear();
    childrenByParent.clear();
    contactsByParent.clear();
    for (final person in customers) {
      final id = textOf(person['id']);
      people[id] = person;
      final parent = textOf(person['referred_by_customer_id']);
      if (parent.isNotEmpty && parent != id) {
        (childrenByParent[parent] ??= []).add(person);
      }
    }
    for (final contact in contacts) {
      final parent = textOf(contact['customer_id']);
      if (parent.isNotEmpty) (contactsByParent[parent] ??= []).add(contact);
    }

    // 客戶詳情和九宮格都從選取的本人往下看。轉成交後沿用同一人的新 ID。
    final selected = textOf(widget.rootCustomer['id']);
    final rootId = selected.startsWith('p:')
        ? nodeId(selected.substring(2))
        : selected;
    setState(() {
      displayRoot = byId(rootId) ?? widget.rootCustomer;
      loading = false;
    });
  }

  List<Map<String, dynamic>> referralsOf(String customerId) =>
      contactsByParent[customerId] ?? const [];

  List<Map<String, dynamic>> directCustomerChildren(String customerId) =>
      childrenByParent[customerId] ?? const [];

  Map<String, dynamic>? convertedChild(
    Map<String, dynamic> referral,
    String parentId,
  ) {
    final direct = byId(textOf(referral['converted_customer_id']));
    if (direct != null) {
      final owner = textOf(direct['referred_by_customer_id']);
      // 舊聯絡人若連到其他分支，只顯示本層聯絡人，不帶入別人的下層。
      if (owner.isEmpty || owner == parentId) return direct;
    }

    final contactId = referral['id']?.toString() ?? '';
    for (final c in directCustomerChildren(parentId)) {
      if (textOf(c['source_contact_id']) == contactId) return c;
    }

    // 舊資料補連結：同一推薦來源且姓名相同時視為同一人。
    final name = textOf(referral['name']).trim();
    if (name.isNotEmpty) {
      for (final c in directCustomerChildren(parentId)) {
        if (textOf(c['name']).trim() == name) return c;
      }
    }
    return null;
  }

  int descendantCount(Map<String, dynamic> customer, [Set<String>? seen]) {
    final visited = seen ?? <String>{};
    final id = customer['id'].toString();
    if (!visited.add(id)) return 0;

    var total = 0;
    final linked = <String>{};

    for (final referral in referralsOf(id)) {
      final child = convertedChild(referral, id);
      if (child == null) {
        total++;
      } else {
        final childId = child['id'].toString();
        if (!linked.add(childId) || visited.contains(childId)) continue;
        total++;
        total += descendantCount(child, visited);
      }
    }

    for (final child in directCustomerChildren(id)) {
      if (linked.contains(child['id'].toString()) || visited.contains(child['id'].toString())) continue;
      total++;
      total += descendantCount(child, visited);
    }

    return total;
  }

  bool subtreeMatches(Map<String, dynamic> customer, String keyword,
      [Set<String>? seen]) {
    if (keyword.isEmpty) return true;

    final visited = seen ?? <String>{};
    final id = customer['id'].toString();
    if (!visited.add(id)) return false;

    if (textOf(customer['name']).toLowerCase().contains(keyword)) return true;

    for (final referral in referralsOf(id)) {
      if (textOf(referral['name']).toLowerCase().contains(keyword)) return true;
      final child = convertedChild(referral, id);
      if (child != null && subtreeMatches(child, keyword, visited)) return true;
    }

    for (final child in directCustomerChildren(id)) {
      if (subtreeMatches(child, keyword, visited)) return true;
    }
    return false;
  }

  Widget statusBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w800,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget customerNode(
    Map<String, dynamic> customer,
    int depth,
    Set<String> visited, {
    String? relation,
  }) {
    final id = customer['id'].toString();
    if (visited.contains(id) || depth > 40) {
      return const SizedBox.shrink();
    }

    final nextVisited = {...visited, id};
    final referrals = referralsOf(id);
    final directChildren = directCustomerChildren(id);
    final linkedCustomerIds = <String>{};
    final keyword = search.text.trim().toLowerCase();

    final directIds = <String>{
      for (final child in directChildren) textOf(child['id']),
    };
    var leaves = 0;
    for (final referral in referrals) {
      final child = convertedChild(referral, id);
      if (child == null) {
        leaves++;
      } else {
        directIds.add(textOf(child['id']));
      }
    }
    directIds.removeAll(nextVisited);
    final directCount = leaves + directIds.length;
    final hasChildren = directCount > 0;
    final shouldAutoCollapse =
        !expandAll && keyword.isEmpty && depth >= 2 && hasChildren && !opened.contains(id);
    final isCollapsed = collapsed.contains(id) || shouldAutoCollapse;

    final childWidgets = <Widget>[];

    if (!isCollapsed || keyword.isNotEmpty) {
      for (final referral in referrals) {
        final child = convertedChild(referral, id);

        if (child != null) {
          if (!linkedCustomerIds.add(child['id'].toString())) continue;

          if (keyword.isEmpty ||
              subtreeMatches(child, keyword) ||
              textOf(referral['name']).toLowerCase().contains(keyword)) {
            childWidgets.add(
              customerNode(
                child,
                depth + 1,
                nextVisited,
                relation: textOf(referral['category']),
              ),
            );
          }
        } else {
          if (keyword.isNotEmpty &&
              !textOf(referral['name']).toLowerCase().contains(keyword)) {
            continue;
          }

          childWidgets.add(
            _leafReferral(
              referral,
              depth + 1,
            ),
          );
        }
      }

      // 補顯示已是成交客戶，但舊資料 contact 關聯缺漏的節點。
      for (final child in directChildren) {
        if (linkedCustomerIds.contains(child['id'].toString())) continue;
        if (keyword.isNotEmpty && !subtreeMatches(child, keyword)) continue;

        childWidgets.add(
          customerNode(
            child,
            depth + 1,
            nextVisited,
          ),
        );
      }
    }

    return Padding(
      padding: EdgeInsets.only(
        left: depth == 0 || depth > 5 ? 0 : 9,
        top: depth == 0 ? 0 : 7,
      ),
      child: Container(
        decoration: depth == 0
            ? null
            : BoxDecoration(
                border: Border(
                  left: BorderSide(color: Colors.grey.shade300),
                ),
              ),
        padding: EdgeInsets.only(left: depth == 0 || depth > 5 ? 0 : 5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Material(
              color: depth == 0 ? const Color(0xFFE8EEF9) : Colors.white,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: hasChildren
                    ? () {
                        setState(() {
                          if (isCollapsed) {
                            opened.add(id);
                            collapsed.remove(id);
                          } else {
                            opened.remove(id);
                            collapsed.add(id);
                          }
                        });
                      }
                    : null,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              textOf(customer['name']),
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              [
                                if (relation != null &&
                                    relation.trim().isNotEmpty)
                                  relation.trim(),
                                '推薦 $directCount 人',
                                if (hasChildren)
                                  '下層 ${descendantCount(customer)} 人',
                              ].join(' · '),
                              style: TextStyle(
                                color: Colors.grey.shade700,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (customer['_active'] == true) statusBadge('經營客戶', const Color(0xFF00786D))
                      else statusBadge('成交客戶', Colors.green),
                      if (hasChildren) ...[
                        const SizedBox(width: 6),
                        Icon(
                          isCollapsed && keyword.isEmpty
                              ? Icons.keyboard_arrow_down
                              : Icons.keyboard_arrow_up,
                          color: Colors.grey.shade700,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            ...childWidgets,
          ],
        ),
      ),
    );
  }

  Widget _leafReferral(Map<String, dynamic> referral, int depth) {
    return Padding(
      padding: EdgeInsets.only(left: 22, top: 7),
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(color: Colors.grey.shade300),
          ),
        ),
        padding: const EdgeInsets.only(left: 12),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        textOf(referral['name']),
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        textOf(referral['category']).isEmpty
                            ? '推薦人脈'
                            : textOf(referral['category']),
                        style: TextStyle(
                          color: Colors.grey.shade700,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                statusBadge(
                  textOf(referral['status']).isEmpty
                      ? '未聯絡'
                      : textOf(referral['status']),
                  textOf(referral['status']) == '已成交'
                      ? Colors.green
                      : textOf(referral['status']) == '待成交'
                          ? Colors.orange
                          : const Color(0xFF315A9B),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('推薦樹狀圖'),
        actions: [
          IconButton(
            tooltip: expandAll ? '恢復精簡顯示' : '全部展開',
            onPressed: () {
              setState(() {
                expandAll = !expandAll;
                collapsed.clear();
                opened.clear();
              });
            },
            icon: Icon(
              expandAll ? Icons.unfold_less : Icons.unfold_more,
            ),
          ),
          IconButton(
            tooltip: '重新整理',
            onPressed: load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : displayRoot == null
              ? const Center(child: Text('找不到推薦關係'))
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final maxWidth = constraints.maxWidth > 1000
                        ? 1000.0
                        : constraints.maxWidth;

                    return RefreshIndicator(
                      onRefresh: load,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 80),
                        children: [
                          Align(
                            alignment: Alignment.topCenter,
                            child: SizedBox(
                              width: maxWidth,
                              child: OceanPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                                Text('下層推薦  ·  ${descendantCount(displayRoot!)} 人',style:const TextStyle(fontWeight:FontWeight.w800,fontSize:18)),
                                const SizedBox(height:12),
                                TextField(
                                style:const TextStyle(color:ink),
                                controller: search,
                                onChanged: (_) => setState(() {}),
                                decoration: InputDecoration(
                                  hintText: '搜尋這位客戶的下層人脈',
                                  prefixIcon: const Icon(Icons.search),
                                  suffixIcon: search.text.isEmpty
                                      ? null
                                      : IconButton(
                                          onPressed: () {
                                            search.clear();
                                            setState(() {});
                                          },
                                          icon: const Icon(Icons.close),
                                        ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                              )])),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Align(
                            alignment: Alignment.topCenter,
                            child: SizedBox(
                              width: maxWidth,
                              child: customerNode(
                                displayRoot!,
                                0,
                                <String>{},
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}
