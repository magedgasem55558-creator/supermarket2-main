import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../database/app_database.dart';
import '../../../providers/database_providers.dart';

class SuppliersPage extends ConsumerStatefulWidget {
  const SuppliersPage({super.key});

  @override
  ConsumerState<SuppliersPage> createState() => _SuppliersPageState();
}

class _SuppliersPageState extends ConsumerState<SuppliersPage> {
  final _searchController = TextEditingController();
  String _search = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _showForm([Supplier? supplier]) async {
    final name = TextEditingController(text: supplier?.name ?? '');
    final phone = TextEditingController(text: supplier?.phone ?? '');
    final address = TextEditingController(text: supplier?.address ?? '');
    final email = TextEditingController(text: supplier?.email ?? '');
    final opening = TextEditingController(
      text: supplier?.openingBalance.toStringAsFixed(2) ?? '0',
    );
    final formKey = GlobalKey<FormState>();
    try {
      final result = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(supplier == null ? 'إضافة مورد' : 'تعديل المورد'),
          content: SizedBox(
            width: 460,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    TextFormField(
                      controller: name,
                      decoration: const InputDecoration(
                        labelText: 'اسم المورد',
                      ),
                      validator: (v) =>
                          v == null || v.trim().isEmpty ? 'الاسم مطلوب' : null,
                    ),
                    TextFormField(
                      controller: phone,
                      decoration: const InputDecoration(labelText: 'الهاتف'),
                    ),
                    TextFormField(
                      controller: address,
                      decoration: const InputDecoration(labelText: 'العنوان'),
                    ),
                    TextFormField(
                      controller: email,
                      decoration: const InputDecoration(
                        labelText: 'البريد الإلكتروني',
                      ),
                    ),
                    if (supplier == null)
                      TextFormField(
                        controller: opening,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'الرصيد الافتتاحي',
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () async {
                if (!formKey.currentState!.validate()) return;
                final service = ref.read(supplierServiceProvider);
                final openingValue = double.tryParse(opening.text) ?? 0;
                if (supplier == null) {
                  await service.create(
                    name: name.text,
                    phone: phone.text.trim().isEmpty ? null : phone.text.trim(),
                    address: address.text.trim().isEmpty
                        ? null
                        : address.text.trim(),
                    email: email.text.trim().isEmpty ? null : email.text.trim(),
                    openingBalance: openingValue,
                  );
                } else {
                  await service.update(
                    supplier,
                    name: name.text,
                    phone: phone.text.trim().isEmpty ? null : phone.text.trim(),
                    address: address.text.trim().isEmpty
                        ? null
                        : address.text.trim(),
                    email: email.text.trim().isEmpty ? null : email.text.trim(),
                  );
                }
                if (context.mounted) Navigator.pop(context, true);
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      );
      if (result == true && mounted) setState(() {});
    } finally {
      name.dispose();
      phone.dispose();
      address.dispose();
      email.dispose();
      opening.dispose();
    }
  }

  Future<double> _paymentAmount(Supplier supplier) async {
    final controller = TextEditingController();
    final result = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('دفعة للمورد ${supplier.name}'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'قيمة الدفعة'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(context, double.tryParse(controller.text) ?? 0),
            child: const Text('تسجيل'),
          ),
        ],
      ),
    );
    controller.dispose();
    return result ?? 0;
  }

  @override
  Widget build(BuildContext context) {
    final dao = ref.watch(suppliersDaoProvider);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('إدارة الموردين'),
          actions: [
            IconButton(
              onPressed: () => _showForm(),
              icon: const Icon(Icons.add),
            ),
          ],
        ),
        body: FutureBuilder<List<Supplier>>(
          future: dao.search(_search),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting)
              return const Center(child: CircularProgressIndicator());
            if (snapshot.hasError)
              return Center(
                child: Text('تعذر تحميل الموردين: ${snapshot.error}'),
              );
            final suppliers = snapshot.data ?? [];
            return Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  TextField(
                    controller: _searchController,
                    onChanged: (value) => setState(() => _search = value),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      labelText: 'بحث بالاسم أو الهاتف أو البريد',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: suppliers.isEmpty
                        ? const Center(child: Text('لا يوجد موردون'))
                        : ListView.separated(
                            itemCount: suppliers.length,
                            separatorBuilder: (_, __) => const Divider(),
                            itemBuilder: (context, index) {
                              final supplier = suppliers[index];
                              return ListTile(
                                leading: const CircleAvatar(
                                  child: Icon(Icons.local_shipping),
                                ),
                                title: Text(supplier.name),
                                subtitle: Text(
                                  '${supplier.phone ?? 'بدون هاتف'}\nالمستحق: ${supplier.currentBalance.toStringAsFixed(2)}',
                                ),
                                isThreeLine: true,
                                trailing: Wrap(
                                  children: [
                                    IconButton(
                                      onPressed: () => _showForm(supplier),
                                      icon: const Icon(Icons.edit_outlined),
                                    ),
                                    IconButton(
                                      onPressed: () async {
                                        try {
                                          await ref
                                              .read(supplierServiceProvider)
                                              .recordPayment(
                                                supplierId: supplier.id,
                                                amount: await _paymentAmount(
                                                  supplier,
                                                ),
                                              );
                                          if (mounted) setState(() {});
                                        } catch (error) {
                                          if (mounted)
                                            ScaffoldMessenger.of(
                                              context,
                                            ).showSnackBar(
                                              SnackBar(
                                                content: Text(error.toString()),
                                              ),
                                            );
                                        }
                                      },
                                      icon: const Icon(Icons.payments_outlined),
                                    ),
                                    IconButton(
                                      onPressed: () async {
                                        try {
                                          await ref
                                              .read(supplierServiceProvider)
                                              .deactivate(supplier.id);
                                          if (mounted) setState(() {});
                                        } catch (error) {
                                          if (mounted)
                                            ScaffoldMessenger.of(
                                              context,
                                            ).showSnackBar(
                                              SnackBar(
                                                content: Text(error.toString()),
                                              ),
                                            );
                                        }
                                      },
                                      icon: const Icon(Icons.delete_outline),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
