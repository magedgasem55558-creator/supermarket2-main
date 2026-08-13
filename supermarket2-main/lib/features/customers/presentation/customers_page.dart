import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../database/app_database.dart';
import '../../../providers/database_providers.dart';

class CustomersPage extends ConsumerStatefulWidget {
  const CustomersPage({super.key});

  @override
  ConsumerState<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends ConsumerState<CustomersPage> {
  final _searchController = TextEditingController();
  late Future<List<Customer>> _customers;
  Map<int, double> _debts = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _load() {
    _customers = ref.read(customersDaoProvider).search(_searchController.text);
    _loadDebts();
  }

  Future<void> _loadDebts() async {
    final debts = await ref
        .read(customerTransactionsDaoProvider)
        .getAllCustomerDebts();
    if (mounted) setState(() => _debts = debts);
  }

  Future<void> _editCustomer([Customer? customer]) async {
    final formKey = GlobalKey<FormState>();
    final name = TextEditingController(text: customer?.name ?? '');
    final phone = TextEditingController(text: customer?.phone ?? '');
    final address = TextEditingController(text: customer?.address ?? '');
    final notes = TextEditingController(text: customer?.notes ?? '');
    try {
      final saved = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(customer == null ? 'إضافة عميل' : 'تعديل العميل'),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'اسم العميل'),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'الاسم مطلوب'
                        : null,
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
                    controller: notes,
                    decoration: const InputDecoration(labelText: 'ملاحظات'),
                    maxLines: 2,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState!.validate())
                  Navigator.pop(context, true);
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      );
      if (saved != true) return;
      final companion = CustomersCompanion(
        id: customer == null
            ? const drift.Value.absent()
            : drift.Value(customer.id),
        name: drift.Value(name.text.trim()),
        phone: drift.Value(
          phone.text.trim().isEmpty ? null : phone.text.trim(),
        ),
        address: drift.Value(
          address.text.trim().isEmpty ? null : address.text.trim(),
        ),
        notes: drift.Value(
          notes.text.trim().isEmpty ? null : notes.text.trim(),
        ),
        isActive: drift.Value(customer?.isActive ?? true),
        createdAt: customer == null
            ? const drift.Value.absent()
            : drift.Value(customer.createdAt),
        updatedAt: drift.Value(DateTime.now()),
      );
      if (customer == null) {
        await ref.read(customersDaoProvider).insertCustomer(companion);
      } else {
        await ref.read(customersDaoProvider).updateCustomer(companion);
      }
      if (mounted) setState(_load);
    } finally {
      name.dispose();
      phone.dispose();
      address.dispose();
      notes.dispose();
    }
  }

  Future<void> _recordPayment(Customer customer) async {
    final debt = _debts[customer.id] ?? 0;
    if (debt <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لا توجد مديونية مستحقة على هذا العميل')),
      );
      return;
    }
    final controller = TextEditingController();
    final amount = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('سداد من ${customer.name}'),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'المبلغ',
            helperText: 'المستحق: ${debt.toStringAsFixed(2)}',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              final value = double.tryParse(controller.text);
              if (value == null || value <= 0 || value > debt) return;
              Navigator.pop(context, value);
            },
            child: const Text('تسجيل السداد'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (amount == null) return;
    await ref
        .read(customerTransactionsDaoProvider)
        .insertTransaction(
          CustomerTransactionsCompanion.insert(
            customerId: customer.id,
            type: 'payment',
            amount: drift.Value(amount),
            notes: const drift.Value('سداد من صفحة العملاء'),
          ),
        );
    if (mounted) {
      setState(_load);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تم تسجيل السداد')));
    }
  }

  Future<void> _showTransactions(Customer customer) async {
    final transactions = await ref
        .read(customerTransactionsDaoProvider)
        .getByCustomerId(customer.id);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('حركات ${customer.name}'),
        content: SizedBox(
          width: 620,
          child: transactions.isEmpty
              ? const Text('لا توجد حركات')
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: transactions.length,
                  itemBuilder: (context, index) {
                    final transaction = transactions[index];
                    final reduction =
                        transaction.type == 'payment' ||
                        transaction.type == 'sale_return';
                    return ListTile(
                      leading: Icon(
                        reduction ? Icons.arrow_downward : Icons.arrow_upward,
                        color: reduction ? Colors.green : Colors.red,
                      ),
                      title: Text(_typeLabel(transaction.type)),
                      subtitle: Text(
                        transaction.createdAt
                            .toLocal()
                            .toString()
                            .split('.')
                            .first,
                      ),
                      trailing: Text(transaction.amount.toStringAsFixed(2)),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }

  String _typeLabel(String type) => switch (type) {
    'credit_sale' => 'بيع آجل',
    'payment' => 'سداد',
    'sale_return' => 'مرتجع بيع',
    _ => type,
  };

  Future<void> _deactivate(Customer customer) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تعطيل العميل'),
        content: Text(
          'سيتم إخفاء ${customer.name} دون حذف حركاته المالية. هل تريد المتابعة؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('تعطيل'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref
        .read(customersDaoProvider)
        .updateCustomer(
          CustomersCompanion(
            id: drift.Value(customer.id),
            name: drift.Value(customer.name),
            phone: drift.Value(customer.phone),
            address: drift.Value(customer.address),
            notes: drift.Value(customer.notes),
            isActive: const drift.Value(false),
            createdAt: drift.Value(customer.createdAt),
            updatedAt: drift.Value(DateTime.now()),
          ),
        );
    if (mounted) setState(_load);
  }

  DataRow _row(Customer customer) {
    final debt = _debts[customer.id] ?? 0;
    return DataRow(
      cells: [
        DataCell(Text(customer.name)),
        DataCell(Text(customer.phone ?? '-')),
        DataCell(Text(customer.address ?? '-')),
        DataCell(
          Text(
            debt.toStringAsFixed(2),
            style: TextStyle(
              color: debt > 0 ? Colors.red : Colors.green,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        DataCell(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'تعديل',
                onPressed: () => _editCustomer(customer),
                icon: const Icon(Icons.edit),
              ),
              IconButton(
                tooltip: 'سداد',
                onPressed: () => _recordPayment(customer),
                icon: const Icon(Icons.payments),
              ),
              IconButton(
                tooltip: 'الحركات',
                onPressed: () => _showTransactions(customer),
                icon: const Icon(Icons.history),
              ),
              IconButton(
                tooltip: 'تعطيل',
                onPressed: () => _deactivate(customer),
                icon: const Icon(Icons.person_off),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('إدارة العملاء والذمم'),
          actions: [
            IconButton(
              onPressed: () => _editCustomer(),
              icon: const Icon(Icons.person_add),
            ),
            IconButton(
              onPressed: () => setState(_load),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _searchController,
                onChanged: (_) => setState(_load),
                decoration: const InputDecoration(
                  labelText: 'بحث بالاسم أو الهاتف',
                  prefixIcon: Icon(Icons.search),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: FutureBuilder<List<Customer>>(
                  future: _customers,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting)
                      return const Center(child: CircularProgressIndicator());
                    if (snapshot.hasError)
                      return Center(
                        child: Text('تعذر تحميل العملاء: ${snapshot.error}'),
                      );
                    final customers = snapshot.data ?? [];
                    if (customers.isEmpty)
                      return const Center(child: Text('لا يوجد عملاء'));
                    return Card(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: DataTable(
                          columns: const [
                            DataColumn(label: Text('الاسم')),
                            DataColumn(label: Text('الهاتف')),
                            DataColumn(label: Text('العنوان')),
                            DataColumn(label: Text('المديونية')),
                            DataColumn(label: Text('الإجراءات')),
                          ],
                          rows: customers.map(_row).toList(),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
