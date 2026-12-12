import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../domain/entities/emergency_contact.dart';
import '../controllers/profile_controller.dart';

class EmergencyContactsPage extends StatefulWidget {
  const EmergencyContactsPage({super.key, this.controller});

  final ProfileController? controller;

  @override
  State<EmergencyContactsPage> createState() => _EmergencyContactsPageState();
}

class _EmergencyContactsPageState extends State<EmergencyContactsPage> {
  List<EmergencyContact> get _contacts =>
      widget.controller?.emergencyContacts ?? [];

  @override
  void initState() {
    super.initState();
    widget.controller?.addListener(_onContactsChanged);
  }

  @override
  void didUpdateWidget(covariant EmergencyContactsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onContactsChanged);
      widget.controller?.addListener(_onContactsChanged);
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_onContactsChanged);
    super.dispose();
  }

  void _onContactsChanged() {
    if (mounted) setState(() {});
  }

  void _addContact() {
    final controller = widget.controller;
    if (controller == null || _contacts.length >= 3) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => AddEmergencyContactPage(
          onContactAdded: controller.addEmergencyContact,
          currentContactCount: _contacts.length,
        ),
      ),
    );
  }

  void _editContact(int index) {
    final controller = widget.controller;
    if (controller == null || index < 0 || index >= _contacts.length) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => AddEmergencyContactPage(
          existingContact: _contacts[index],
          onContactAdded: (contact) =>
              controller.updateEmergencyContact(index, contact),
          currentContactCount: _contacts.length,
        ),
      ),
    );
  }

  Future<void> _deleteContact(int index) async {
    final controller = widget.controller;
    if (controller == null || index < 0 || index >= _contacts.length) return;
    if (_contacts.length == 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('At least one emergency contact is required.'),
        ),
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete emergency contact?'),
        content: Text('Remove ${_contacts[index].name} from your contacts?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await controller.removeEmergencyContact(index);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Emergency contact deleted.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not delete contact: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final canAddMore = _contacts.length < 3;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: Colors.black, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text(
          'Profile',
          style: TextStyle(
            color: Colors.black,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: false,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Contacts',
                style: TextStyle(fontSize: 32, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              const Text(
                'Notified by SMS with your live map link during an SOS.',
                style: TextStyle(
                  fontSize: 14,
                  color: Color(0xFF8C8D93),
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 24),
              if (_contacts.isEmpty)
                Container(
                  padding: const EdgeInsets.all(24),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Center(
                    child: Text(
                      'No emergency contacts added',
                      style: TextStyle(fontSize: 14, color: Color(0xFF8C8D93)),
                    ),
                  ),
                ),
              ..._contacts.asMap().entries.map((entry) {
                final index = entry.key;
                final contact = entry.value;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _ContactCard(
                    contact: contact,
                    onTap: () => _editContact(index),
                    onDelete: () => _deleteContact(index),
                    canDelete: _contacts.length > 1,
                  ),
                );
              }),
              if (canAddMore)
                _AddContactCard(
                  currentCount: _contacts.length,
                  maxCount: 3,
                  onTap: _addContact,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ContactCard extends StatelessWidget {
  const _ContactCard({
    required this.contact,
    required this.onTap,
    required this.onDelete,
    required this.canDelete,
  });

  final EmergencyContact contact;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final bool canDelete;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: const Color(0xFFF5F5F7),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.phone_outlined,
                size: 22,
                color: Color(0xFF6B6C72),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    contact.name,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.black,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${contact.relation} · ${contact.phoneNumber}',
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF8C8D93),
                    ),
                  ),
                ],
              ),
            ),
            if (contact.isFirstCall)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFEBEC),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  '1st call',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFE51D24),
                  ),
                ),
              ),
            IconButton(
              tooltip: 'Edit contact',
              onPressed: onTap,
              icon: const Icon(Icons.edit_outlined, color: Color(0xFF6B6C72)),
            ),
            IconButton(
              tooltip: canDelete ? 'Delete contact' : 'One contact is required',
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline, color: Color(0xFFE51D24)),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddContactCard extends StatelessWidget {
  const _AddContactCard({
    required this.currentCount,
    required this.maxCount,
    required this.onTap,
  });

  final int currentCount;
  final int maxCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE5E5E7), width: 1.5),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: const Color(0xFFF5F5F7),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.add, size: 22, color: Color(0xFF6B6C72)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Add contact $currentCount of $maxCount',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.black,
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Reached if your primary contact doesn\'t answer',
                    style: TextStyle(fontSize: 13, color: Color(0xFF8C8D93)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AddEmergencyContactPage extends StatefulWidget {
  const AddEmergencyContactPage({
    super.key,
    required this.onContactAdded,
    required this.currentContactCount,
    this.existingContact,
  });

  final Future<void> Function(EmergencyContact) onContactAdded;
  final int currentContactCount;
  final EmergencyContact? existingContact;

  @override
  State<AddEmergencyContactPage> createState() =>
      _AddEmergencyContactPageState();
}

class _AddEmergencyContactPageState extends State<AddEmergencyContactPage> {
  static const _relations = <String>[
    'spouse',
    'parent',
    'child',
    'sibling',
    'relative',
    'friend',
    'guardian',
    'other',
  ];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  String? _selectedRelation;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingContact;
    _nameController = TextEditingController(text: existing?.name);
    _phoneController = TextEditingController(
      text: _nationalNumber(existing?.phoneNumber ?? ''),
    );
    final relation = existing?.relation.trim().toLowerCase();
    _selectedRelation = relation == null || relation.isEmpty
        ? null
        : (_relations.contains(relation) ? relation : 'other');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _saveContact() async {
    if (_isSaving || !(_formKey.currentState?.validate() ?? false)) return;
    final digits = _phoneController.text.replaceAll(RegExp(r'\D'), '');
    final nationalNumber = digits.startsWith('0')
        ? digits.substring(1)
        : digits;
    if (!RegExp(r'^9\d{9}$').hasMatch(nationalNumber)) {
      _formKey.currentState?.validate();
      return;
    }
    setState(() => _isSaving = true);
    try {
      final contact = EmergencyContact(
        name: _nameController.text.trim(),
        relation: _selectedRelation!,
        phoneNumber: '+63$nationalNumber',
      );
      await widget.onContactAdded(contact);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save contact: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  static String _nationalNumber(String value) {
    var digits = value.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('63')) digits = digits.substring(2);
    if (digits.startsWith('0')) digits = digits.substring(1);
    return digits;
  }

  void _formatPhoneInput() {
    final digits = _phoneController.text.replaceAll(RegExp(r'\D'), '');
    final national = digits.startsWith('0') ? digits.substring(1) : digits;
    final capped = national.length > 10 ? national.substring(0, 10) : national;
    if (capped != _phoneController.text) {
      _phoneController.value = TextEditingValue(
        text: capped,
        selection: TextSelection.collapsed(offset: capped.length),
      );
    }
  }

  String? _validatePhone(String? value) {
    final digits = (value ?? '').replaceAll(RegExp(r'\D'), '');
    final nationalNumber = digits.startsWith('0')
        ? digits.substring(1)
        : digits;
    return RegExp(r'^9\d{9}$').hasMatch(nationalNumber)
        ? null
        : 'Enter 10 digits after +63.';
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existingContact != null;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: Colors.black, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          isEditing ? 'Edit Contact' : 'Add Contact',
          style: const TextStyle(
            color: Colors.black,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: false,
        actions: [
          TextButton(
            onPressed: _isSaving ? null : _saveContact,
            child: const Text(
              'Save',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Color(0xFFE51D24),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Contact Information',
                  style: TextStyle(
                    fontSize: 13,
                    color: Color(0xFF8C8D93),
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 12),
                _buildTextField(
                  controller: _nameController,
                  label: 'Full name',
                  hint: 'Enter full name',
                  validator: (value) =>
                      value?.trim().isEmpty ?? true ? 'Name is required' : null,
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  value: _selectedRelation,
                  decoration: InputDecoration(
                    labelText: 'Relationship',
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFFE5E5E7)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFFE5E5E7)),
                    ),
                  ),
                  items: _relations
                      .map(
                        (relation) => DropdownMenuItem(
                          value: relation,
                          child: Text(
                            '${relation[0].toUpperCase()}${relation.substring(1)}',
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (value) =>
                      setState(() => _selectedRelation = value),
                  validator: (value) =>
                      value == null ? 'Relationship is required' : null,
                ),
                const SizedBox(height: 16),
                _buildTextField(
                  controller: _phoneController,
                  label: 'Phone number',
                  hint: '9XX XXX XXXX',
                  keyboardType: TextInputType.phone,
                  validator: _validatePhone,
                  prefixText: '+63 ',
                  onChanged: (_) => _formatPhoneInput(),
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(11),
                  ],
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
    String? prefixText,
    ValueChanged<String>? onChanged,
    List<TextInputFormatter>? inputFormatters,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Colors.black,
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          validator: validator,
          onChanged: onChanged,
          inputFormatters: inputFormatters,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(color: Color(0xFFB8B9BE)),
            prefixText: prefixText,
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFE5E5E7)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFE5E5E7)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(
                color: Color(0xFFE51D24),
                width: 1.5,
              ),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Colors.redAccent),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 14,
            ),
          ),
        ),
      ],
    );
  }
}
