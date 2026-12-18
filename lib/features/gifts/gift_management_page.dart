import '../../core/black_diamond.dart';
import '../../core/preferences.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'gift_repository.dart';
import 'customer_gift_page.dart';
import 'gift_delivery_progress_page.dart';

class GiftManagementPage extends StatefulWidget {
  const GiftManagementPage({super.key});

  @override
  State<GiftManagementPage> createState() => _GiftManagementPageState();
}

class _GiftManagementPageState extends State<GiftManagementPage> {
  final GiftRepository repo = GiftRepository();

  final NumberFormat currency = NumberFormat.decimalPattern('zh_TW');

  String selectedFilter = '黑鑽級';
  int sent=0;

  bool loading = true;

  String? error;

  List<FamilyGiftSummary> families = [];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (mounted) {
      setState(() {
        loading = true;
        error = null;
      });
    }

    try {
      final (result,records) = await (repo.familySummaries(),repo.giftDeliveryMap('customer')).wait;

      if (!mounted) return;

      setState(() {
        families = result;
        sent=result.where((f)=>records[f.familyId]?.delivered==true).length;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  List<FamilyGiftSummary> get filteredFamilies {
    if (selectedFilter == '躉繳客戶') {
      return families.where((e) => e.lumpSumTotal > 0).toList();
    }

    return families.where((e) => e.tierName == selectedFilter).toList();
  }

  Future<void> openFamilyEditor({
    FamilyGiftSummary? family,
  }) async {
    try {
      final customers = await repo.customers();

      final assigned = await repo.assignedCustomerIds(
        excludingFamilyId: family?.familyId,
      );

      if (!mounted) return;

      final available = customers
          .where(
            (customer) => !assigned.contains(
              customer['id']?.toString(),
            ),
          )
          .toList();

      final familyNameController = TextEditingController(
        text: family?.familyName ?? '',
      );

      final searchController = TextEditingController();

      final selectedIds = <String>{...?family?.memberIds};

      String? primaryId = family?.primaryCustomerId;

      String searchText = '';

      final saved = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          return StatefulBuilder(
            builder: (context, setDialogState) {
              final visibleCustomers = available.where(
                (customer) {
                  final name = customer['name']?.toString().toLowerCase() ?? '';

                  return searchText.isEmpty ||
                      name.contains(
                        searchText.toLowerCase(),
                      );
                },
              ).toList();

              final selectedCustomers = available
                  .where(
                    (customer) => selectedIds.contains(
                      customer['id']?.toString(),
                    ),
                  )
                  .toList();

              return AlertDialog(
                title: Text(
                  family == null ? '建立家庭' : '修改家庭',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                content: SizedBox(
                  width: 540,
                  height: MediaQuery.of(context).size.height * 0.72,
                  child: Column(
                    children: [
                      TextField(
                        controller: familyNameController,
                        decoration: const InputDecoration(
                          labelText: '家庭名稱',
                          hintText: '例如：王聖恩家庭',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: searchController,
                        decoration: const InputDecoration(
                          labelText: '搜尋客戶',
                          prefixIcon: Icon(Icons.search),
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (value) {
                          setDialogState(() {
                            searchText = value;
                          });
                        },
                      ),
                      const SizedBox(height: 14),
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '家庭成員',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Expanded(
                        child: ListView.builder(
                          itemCount: visibleCustomers.length,
                          itemBuilder: (context, index) {
                            final customer = visibleCustomers[index];

                            final id = customer['id'].toString();

                            final name = customer['name']?.toString() ?? '未命名';

                            return CheckboxListTile(
                              value: selectedIds.contains(
                                id,
                              ),
                              title: Text(name),
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              onChanged: (value) {
                                setDialogState(() {
                                  if (value == true) {
                                    selectedIds.add(id);

                                    primaryId ??= id;
                                  } else {
                                    selectedIds.remove(id);

                                    if (primaryId == id) {
                                      primaryId = selectedIds.isEmpty
                                          ? null
                                          : selectedIds.first;
                                    }
                                  }
                                });
                              },
                            );
                          },
                        ),
                      ),
                      if (selectedCustomers.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String>(
                          key: ValueKey(
                            '$primaryId-${selectedIds.length}',
                          ),
                          initialValue: selectedIds.contains(primaryId)
                              ? primaryId
                              : selectedIds.first,
                          decoration: const InputDecoration(
                            labelText: '主要收禮人',
                            border: OutlineInputBorder(),
                          ),
                          items: selectedCustomers
                              .map(
                                (customer) => DropdownMenuItem<String>(
                                  value: customer['id'].toString(),
                                  child: Text(
                                    customer['name']?.toString() ?? '未命名',
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (value) {
                            setDialogState(() {
                              primaryId = value;
                            });
                          },
                        ),
                      ],
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(
                      dialogContext,
                      false,
                    ),
                    child: const Text('取消'),
                  ),
                  FilledButton(
                    onPressed: () async {
                      if (familyNameController.text.trim().isEmpty ||
                          selectedIds.isEmpty) {
                        ScaffoldMessenger.of(
                          context,
                        ).showSnackBar(
                          const SnackBar(
                            content: Text(
                              '請輸入家庭名稱並選擇家庭成員',
                            ),
                          ),
                        );

                        return;
                      }

                      primaryId ??= selectedIds.first;

                      await repo.saveFamily(
                        familyId: family?.familyId,
                        familyName: familyNameController.text,
                        customerIds: selectedIds.toList(),
                        primaryCustomerId: primaryId!,
                        giftQuantity: family?.giftQuantity??1,
                      );

                      if (dialogContext.mounted) {
                        Navigator.pop(
                          dialogContext,
                          true,
                        );
                      }
                    },
                    child: Text(
                      family == null ? '建立家庭' : '儲存修改',
                    ),
                  ),
                ],
              );
            },
          );
        },
      );

      familyNameController.dispose();
      searchController.dispose();

      if (saved == true) {
        await load();
      }
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '家庭資料儲存失敗：$e',
          ),
        ),
      );
    }
  }

  Widget familyCard(
    FamilyGiftSummary family,
  ) {
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    family.familyName,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                if(family.tierName==BlackDiamond.name)const DiamondBadge() else
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(99),
                    color: Theme.of(context).colorScheme.primaryContainer,
                  ),
                  child: Text(
                    family.tierName,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                IconButton(
                  tooltip: '修改家庭',
                  onPressed: () {
                    openFamilyEditor(family: family);
                  },
                  icon: const Icon(
                    Icons.edit_outlined,
                    size: 22,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              '有效年繳：\$${currency.format(family.annualPremium)}',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '躉繳累計：\$${currency.format(family.lumpSumTotal)}',
            ),
            const SizedBox(height: 6),
            Text(
              '家庭成員：${family.memberCount} 人',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              family.memberNames.join('、'),
              style: TextStyle(
                color: Colors.grey.shade700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '主要收禮人：${family.primaryRecipient}',
            ),
            const SizedBox(height: 6),
            Text(
              '本次送禮：${family.giftQuantity} 份',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget giftEntryCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(child:ListTile(onTap:onTap,
      leading:CircleAvatar(backgroundColor:const Color(0xFFE2F4F0),child:Icon(icon,color:teal)),
      title:Text(title,style:const TextStyle(fontWeight:FontWeight.w800,fontSize:17)),
      subtitle:Text(subtitle),trailing:const Icon(Icons.chevron_right)));
  }

  Future<void> showFamilyManagement() async {
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: const Color(0xFFF5F7FB),
      builder: (sheetContext) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.86,
          minChildSize: 0.55,
          maxChildSize: 0.95,
          builder: (context, scrollController) {
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 12, 10),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          '家庭管理',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: '關閉',
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () async {
                        Navigator.pop(sheetContext);
                        await openFamilyEditor();

                      },
                      icon: const Icon(Icons.add),
                      label: const Text('建立家庭'),
                    ),
                  ),
                ),
                Expanded(
                  child: families.isEmpty
                      ? const Center(
                          child: Text('目前尚未建立家庭'),
                        )
                      : ListView.separated(
                          controller: scrollController,
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
                          itemCount: families.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final family = families[index];

                            return Card(
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                  vertical: 10,
                                ),
                                title: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        family.familyName,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    if(family.tierName==BlackDiamond.name)const DiamondBadge() else
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFE4EBFF),
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                      child: Text(
                                        family.tierName,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                subtitle: Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    '${family.memberCount} 人｜主要收禮人：${family.primaryRecipient}',
                                  ),
                                ),
                                trailing: const Icon(Icons.edit_outlined),
                                onTap: () async {
                                  Navigator.pop(sheetContext);
                                  await openFamilyEditor(family: family);

                                  if (mounted) {
                                    await load();
                                  }
                                },
                              ),
                            );
                          },
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget tierCard(int i) {
    final name = tierNames[i];
    final diamond = name == BlackDiamond.name;
    final count = families.where((f) => f.tierName == name).length;
    final thresholds = Preferences.values;
    final hint = i == 0 ? '未達金級' :
        '年繳達 ${currency.format(thresholds[5+i])} 元\n或躉繳達 ${currency.format(thresholds[8+i])} 元';
    final tile = ListTile(
      title: diamond ? const Row(children:[
        Icon(Icons.diamond_outlined,color:BlackDiamond.champagne,size:21),
        SizedBox(width:6),
        Flexible(child:Text(BlackDiamond.name,style:TextStyle(color:BlackDiamond.champagne,
          fontWeight:FontWeight.w800,letterSpacing:.8))),
      ]) : Text(name,style:const TextStyle(fontWeight:FontWeight.w800,color:ink)),
      subtitle: Text(hint,style:TextStyle(height:1.45,
        color:diamond ? BlackDiamond.text : null)),
      isThreeLine:i>0,
      trailing: Row(mainAxisSize:MainAxisSize.min,children:[
        Text(loading?'…':'$count 戶',style:TextStyle(fontSize:16,fontWeight:FontWeight.w800,
          color:diamond ? BlackDiamond.champagne : teal)),
        Icon(Icons.chevron_right_rounded,color:diamond ? BlackDiamond.champagne : teal,size:20),
      ]),
      onTap:() async {
        await Navigator.push(context,MaterialPageRoute(builder:(_)=>CustomerGiftPage(initialTier:name)));
        if(mounted)await load();
      },
    );
    if(!diamond)return Card(child:tile);
    return Card(
      clipBehavior:Clip.antiAlias,
      color:BlackDiamond.charcoal,
      shape:BlackDiamond.cardShape,
      child:Ink(decoration:const BoxDecoration(gradient:BlackDiamond.surface),
        child:tile),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: const Text(
          '送禮管理',
          style: TextStyle(
            fontWeight: FontWeight.w800,
          ),
        ),
        actions: [
          IconButton(
            tooltip: '家庭管理',
            onPressed: showFamilyManagement,
            icon: const Icon(Icons.family_restroom_rounded),
          ),
          IconButton(
            tooltip: '重新整理',
            onPressed: load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(onRefresh:load,child:ListView(
        physics:const AlwaysScrollableScrollPhysics(),
        padding:const EdgeInsets.fromLTRB(16,8,16,36),children:[
          OceanPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            const Text('家庭送禮進度',style:TextStyle(fontWeight:FontWeight.w700)),
            const SizedBox(height:10),
            Text(loading?'讀取中…':'已送 $sent / ${families.length} 戶',style:const TextStyle(fontSize:24,fontWeight:FontWeight.w800)),
            const SizedBox(height:12),
            LinearProgressIndicator(value:loading?null:families.isEmpty?0.0:sent/families.length,
              color:const Color(0xFF82E6D0),backgroundColor:Colors.white24,minHeight:7,borderRadius:BorderRadius.circular(8)),
            const SizedBox(height:12),
            Text('待送 ${families.length-sent} 戶  ·  共 ${families.fold<int>(0,(n,f)=>n+f.giftQuantity)} 份'),
          ])),
          if(families.any((f)=>f.pendingRate))const Text('部分家庭有待確認附約費率，分級暫沿用該附約上次儲存值。'),
          if(error!=null)TextButton(onPressed:load,child:const Text('進度讀取失敗，點此重試')),
          const SizedBox(height:12),
          giftEntryCard(icon:Icons.people_alt_rounded,title:'客戶送禮',subtitle:'分級、查詢家庭與勾選送禮進度',onTap:()async{
            await Navigator.push(context,MaterialPageRoute(builder:(_)=>const CustomerGiftPage()));
            if(mounted)await load();
          }),
          giftEntryCard(icon:Icons.handshake_rounded,title:'經營送禮',subtitle:'查看經營名單及待送人員',onTap:(){
            Navigator.push(context,MaterialPageRoute(builder:(_)=>const GiftDeliveryProgressPage(personType:'prospect',title:'經營送禮進度')));
          }),
          const SizedBox(height:16),
          const Text('家庭級距',style:TextStyle(fontSize:18,fontWeight:FontWeight.w800,color:ink)),
          const SizedBox(height:8),
          for(int i=3;i>=0;i--)tierCard(i),
        ])),
    );
  }
}
