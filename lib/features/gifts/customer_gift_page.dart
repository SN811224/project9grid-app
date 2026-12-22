import '../../core/black_diamond.dart';
import '../../core/preferences.dart';
import '../../core/money.dart';
import 'package:flutter/material.dart';

import 'gift_repository.dart';

class CustomerGiftPage extends StatefulWidget {
  final String initialTier;
  final List<FamilyGiftSummary>? initialFamilies;
  final Map<String,GiftDeliveryRecord>? initialRecords;
  final void Function(List<FamilyGiftSummary>,Map<String,GiftDeliveryRecord>)? onLoaded;
  final void Function(String,GiftDeliveryRecord)? onDelivered;
  const CustomerGiftPage({super.key,this.initialTier='送禮進度',this.initialFamilies,this.initialRecords,this.onLoaded,this.onDelivered});

  @override
  State<CustomerGiftPage> createState() => _CustomerGiftPageState();
}

class _CustomerGiftPageState extends State<CustomerGiftPage> {
  final GiftRepository repo = GiftRepository();

  bool get tierMode => widget.initialTier != '送禮進度';
  late String selectedFilter = widget.initialTier;
  String query='';
  bool pendingOnly=false;
  bool loading = true;
  String? error;

  List<FamilyGiftSummary> families = [];
  Map<String, GiftDeliveryRecord> records = {};

  static const filters = [
    '送禮進度',
    '黑鑽級',
    '白金級',
    '金級',
    '銀級',
  ];

  @override
  void initState() {
    super.initState();
    if(widget.initialFamilies!=null&&widget.initialRecords!=null){
      families=widget.initialFamilies!;
      records=Map.of(widget.initialRecords!);
      loading=false;
    }else{load();}
  }
  final pending=<String>{};
  bool resetting=false;
  int version=0;
  Future<void> load() async {
    if(pending.isNotEmpty || resetting)return;
    final request=++version;
    final sync=widget.onLoaded;
    try {
      final (familyResult,deliveryResult)=await (repo.familySummaries(),repo.giftDeliveryMap('customer')).wait;
      if(request!=version)return;
      sync?.call(familyResult,deliveryResult);
      if(!mounted)return;
      setState(() {
        families = familyResult;
        records = deliveryResult;
        loading = false;
        error = null;
      });
    } catch (e) {
      if (!mounted || request!=version) return;

      setState(() {
        loading = false;
        error = e.toString();
      });
    }
  }

  List<FamilyGiftSummary> get filteredFamilies {
    return families.where((family)=>
      (selectedFilter=='送禮進度' || family.tierName==selectedFilter) &&
      (!pendingOnly || !delivered(family.familyId)) &&
      (query.isEmpty || [family.familyName,...family.memberNames,family.primaryRecipient].join(' ').toLowerCase().contains(query))).toList();
  }

  bool delivered(String familyId) {
    return records[familyId]?.delivered == true;
  }

  int get deliveredCount {
    return families.where((family) => delivered(family.familyId)).length;
  }

  Future<void> toggleDelivered(
    FamilyGiftSummary family,
    bool value,
  ) async {
    final id = family.familyId;
    if(resetting||!pending.add(id))return;
    version++;
    final previous = records[id];
    final update=widget.onDelivered;

    setState(() {
      records[id] = GiftDeliveryRecord(
        personType: 'customer',
        personId: id,
        delivered: value,
        deliveredAt: value ? DateTime.now() : null,
      );
    });

    try {
      await repo.setGiftDelivered(
        personType: 'customer',
        personId: id,
        delivered: value,
      );
      update?.call(id,records[id]!);
    } catch (e) {
      if (!mounted) return;

      setState(() {
        if (previous == null) {
          records.remove(id);
        } else {
          records[id] = previous;
        }
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('儲存失敗：$e'),
        ),
      );
    } finally {
      pending.remove(id);
      if(mounted)setState((){});
    }
  }

  Future<void> resetProgress() async {
    if (families.isEmpty) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('重設送禮進度'),
          content: const Text(
            '確定要清除所有客戶送禮勾選嗎？\n家庭與分級資料不會被刪除。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('全部清除'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || pending.isNotEmpty || resetting || !mounted) return;
    final sync=widget.onLoaded;
    version++;
    setState(()=>resetting=true);

    try {
      await repo.resetGiftDeliveries('customer');
      sync?.call(families,{});

      if (!mounted) return;

      setState(() {
        records = {};
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('已清除客戶送禮進度'),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('重設失敗：$e'),
        ),
      );
    } finally {
      if(mounted)setState(()=>resetting=false);
    }
  }

  Widget progressSummary() {
    final scope = families.where((f)=>selectedFilter=='送禮進度'||f.tierName==selectedFilter);
    final total = scope.length;
    final done = scope.where((f)=>delivered(f.familyId)).length;
    final remaining = total - done;
    final progress = total == 0 ? 0.0 : done / total;

    return OceanPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text('已送 $done / $total 戶  ·  待送 $remaining 戶',style:const TextStyle(fontWeight:FontWeight.w800,fontSize:18)),
      const SizedBox(height:12),
      LinearProgressIndicator(value:progress,minHeight:6,color:const Color(0xFF82E6D0),backgroundColor:Colors.white24),
      const SizedBox(height:12),
      for(final tier in tierNames.reversed)
        if(selectedFilter=='送禮進度'||selectedFilter==tier)
        InkWell(onTap:()=>setState(()=>selectedFilter=tier),child:Padding(padding:const EdgeInsets.symmetric(vertical:4),child:OverflowBar(
          alignment:MainAxisAlignment.spaceBetween,spacing:8,overflowSpacing:4,children:[
          GiftBadge(tier),
          Text('已送 ${families.where((f)=>f.tierName==tier && delivered(f.familyId)).length} / ${families.where((f)=>f.tierName==tier).length} 戶'),
        ])))
    ]));
  }

  Widget tierCard(GiftPalette palette, bool diamond, Widget child) {
    return Card(
      shape: palette.border,
      color: diamond ? BlackDiamond.charcoal : palette.tint,
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: diamond ? Clip.antiAlias : null,
      child: diamond
          ? Ink(
              decoration: const BoxDecoration(gradient: BlackDiamond.surface),
              child: DefaultTextStyle.merge(
                style: const TextStyle(color: BlackDiamond.text),
                child: child,
              ),
            )
          : child,
    );
  }

  Widget deliveryCard(FamilyGiftSummary family) {
    final isDelivered = delivered(family.familyId);
    final palette=GiftPalette.of(family.tierName);
    final diamond = family.tierName == BlackDiamond.name;

    return tierCard(
      palette,
      diamond,
      CheckboxListTile(
        side: diamond ? const BorderSide(color: BlackDiamond.champagne, width: 2) : null,
        activeColor: diamond ? BlackDiamond.champagne : palette.accent,
        checkColor: diamond ? BlackDiamond.charcoal : palette.onAccent,
        value: isDelivered,
        onChanged: resetting||pending.contains(family.familyId)?null:(value) {
          if (value == null) return;
          toggleDelivered(family, value);
        },
        controlAffinity: ListTileControlAffinity.trailing,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 10,
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                family.familyName+(family.pendingRate?' · 費率待確認':''),
                style: TextStyle(
                  color: diamond ? BlackDiamond.champagne : null,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  decoration: isDelivered ? TextDecoration.lineThrough : null,
                ),
              ),
            ),
            GiftBadge(family.tierName),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            '主要收禮人：${family.primaryRecipient}｜本次送禮：${family.giftQuantity} 份',
            style: diamond ? const TextStyle(color: BlackDiamond.text) : null,
          ),
        ),
      ),
    );
  }

  Future<void> openFamilyEditor({
    FamilyGiftSummary? family,
  }) async {
    try {
      final (customers,assigned)=await (
        repo.customers(),repo.assignedCustomerIds(excludingFamilyId:family?.familyId),
      ).wait;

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

      if (saved == true && mounted) {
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

  Widget familyCard(FamilyGiftSummary family) {
    final palette=GiftPalette.of(family.tierName);
    final diamond = family.tierName == BlackDiamond.name;
    return InkWell(
        onTap: () => openFamilyEditor(family: family),
        child: tierCard(
          palette,
          diamond,
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        family.familyName+(family.pendingRate?' · 費率待確認':''),
                        style: TextStyle(
                          color: diamond ? BlackDiamond.champagne : null,
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    GiftBadge(family.tierName),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  '年繳  ${moneyText(family.annualPremium)} 元  ·  躉繳  ${moneyText(family.lumpSumTotal)} 元',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(family.memberNames.join('、')),
                const SizedBox(height: 6),
                Text('主要收禮人：${family.primaryRecipient}'),
                const SizedBox(height: 6),
                Text(
                  '本次送禮：${family.giftQuantity} 份',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ));
  }

  @override
  Widget build(BuildContext context) {
    final visibleFamilies = filteredFamilies;

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Text(
          tierMode?'家庭級距':'客戶送禮',
          style: const TextStyle(
            fontWeight: FontWeight.w800,
          ),
        ),
        actions: [
          IconButton(
            tooltip: '重新整理資料',
            icon: const Icon(Icons.refresh),
            onPressed: load,
          ),
          if (tierMode)
            IconButton(
              tooltip: '新增家庭',
              icon: const Icon(Icons.add),
              onPressed: pending.isNotEmpty||resetting||loading?null:() => openFamilyEditor(),
            ),
          if (!tierMode && selectedFilter == '送禮進度')
            TextButton.icon(
              onPressed: resetting||pending.isNotEmpty?null:resetProgress,
              icon: const Icon(Icons.restart_alt_rounded),
              label: const Text(
                '重設',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: load,
        child: CustomScrollView(physics:const AlwaysScrollableScrollPhysics(),
          slivers:[SliverPadding(padding:const EdgeInsets.fromLTRB(20,16,20,0),
            sliver:SliverList.list(
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: filters.map((filter) {
                  final palette = GiftPalette.byName[filter];
                  final selected = selectedFilter == filter;
                  final icon = palette?.icon ??
                      (tierMode ? Icons.family_restroom_rounded : Icons.apps_rounded);
                  final ink = palette == null
                      ? const Color(0xFF174C56)
                      : (selected ? palette.onAccent : palette.ink);
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(
                        filter == '送禮進度' ? (tierMode ? '全部家庭' : '全部') : filter,
                        maxLines: 1,
                        softWrap: false,
                      ),
                      selected: selected,
                      showCheckmark: false,
                      avatar: SizedBox.square(
                        dimension: 18,
                        child: Icon(selected ? Icons.check_rounded : icon,
                            size: 18, color: ink),
                      ),
                      backgroundColor: palette?.surface ?? Colors.white,
                      selectedColor: palette?.accent ?? const Color(0xFFCCEEE8),
                      side: BorderSide(
                        color: palette?.edge ?? (selected ? const Color(0xFF21867D) : const Color(0xFFD7E4EB)),
                        width: 1,
                      ),
                      labelStyle: TextStyle(fontWeight: FontWeight.w800, color: ink),
                      onSelected: (_) => setState(() => selectedFilter = filter),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 18),
            if (loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 60),
                child: Center(
                  child: CircularProgressIndicator(),
                ),
              )
            else if (error != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text('資料讀取失敗\n$error'),
                ),
              )
            else ...[
              if (!tierMode) ...[
                progressSummary(),
                const SizedBox(height: 16),
              ],
              TextField(onChanged:(v)=>setState(()=>query=v.trim().toLowerCase()),decoration:const InputDecoration(
                prefixIcon:Icon(Icons.search),hintText:'搜尋家庭、成員或收禮人')),
              Row(children:[Expanded(child:Text('共 ${visibleFamilies.length} 戶')),FilterChip(label:const Text('只看待送'),selected:pendingOnly,onSelected:(v)=>setState(()=>pendingOnly=v))]),
              if (visibleFamilies.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(
                      child: Text('目前沒有資料'),
                    ),
                  ),
                )
            ],
          ])),
          if (!loading && error==null)
            SliverPadding(padding:const EdgeInsets.fromLTRB(20,0,20,40),
              sliver:SliverList.builder(itemCount:visibleFamilies.length,itemBuilder:(_,i){
                final f=visibleFamilies[i];
                return KeyedSubtree(key:ValueKey(f.familyId),child:tierMode?familyCard(f):deliveryCard(f));
              })),
          ],
        ),
      ),
    );
  }
}
