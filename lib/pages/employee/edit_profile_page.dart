import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/profile_service.dart';
import '../../utils/error_handler.dart';

class EditProfilePage extends StatefulWidget {
  final Map<String, dynamic> profile;

  const EditProfilePage({super.key, required this.profile});

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  final ProfileService _profileService = ProfileService();
  final ImagePicker _imagePicker = ImagePicker();

  // ── Form keys ────────────────────────────────────────────────────────────────
  final _profileFormKey = GlobalKey<FormState>();
  final _passwordFormKey = GlobalKey<FormState>();

  // ── Controllers: data pribadi ────────────────────────────────────────────────
  late TextEditingController _nameCtrl;
  late TextEditingController _phoneCtrl;
  late TextEditingController _addressCtrl;

  // ── Controllers: password ────────────────────────────────────────────────────
  final _oldPassCtrl = TextEditingController();
  final _newPassCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();

  // ── State ────────────────────────────────────────────────────────────────────
  bool _isSavingProfile = false;
  bool _isSavingPassword = false;
  bool _isUploadingPhoto = false;
  bool _isDeletingPhoto = false;
  String? _avatarUrl;
  bool _obscureOld = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;

  // ── Read-only info from auth / profile ───────────────────────────────────────
  String get _email =>
      Supabase.instance.client.auth.currentUser?.email ?? '-';

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(
      text: widget.profile['full_name'] ?? '',
    );
    _phoneCtrl = TextEditingController(
      text: widget.profile['phone_number'] ?? '',
    );
    _addressCtrl = TextEditingController(
      text: widget.profile['address'] ?? '',
    );
    _avatarUrl = widget.profile['avatar_url'] as String?;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _oldPassCtrl.dispose();
    _newPassCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  // ── Helpers ──────────────────────────────────────────────────────────────────

  void _showMessage(String message, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: color),
    );
  }

  // ── Photo picker & delete ─────────────────────────────────────────────────────

  bool get _photoIsBusy => _isUploadingPhoto || _isDeletingPhoto;

  void _showPhotoOptions() {
    final hasPhoto = _avatarUrl != null && _avatarUrl!.isNotEmpty;

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => SafeArea(
        child: Wrap(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Text(
                'Foto Profil',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                  color: Colors.grey.shade800,
                ),
              ),
            ),
            const Divider(height: 8),
            ListTile(
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.purple.shade50,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.camera_alt_rounded, color: Colors.purple.shade600),
              ),
              title: const Text('Ambil dari Kamera'),
              onTap: () {
                Navigator.pop(context);
                _pickAndUploadAvatar(ImageSource.camera);
              },
            ),
            ListTile(
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.photo_library_rounded, color: Colors.blue.shade600),
              ),
              title: const Text('Pilih dari Galeri'),
              onTap: () {
                Navigator.pop(context);
                _pickAndUploadAvatar(ImageSource.gallery);
              },
            ),
            if (hasPhoto)
              ListTile(
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.delete_rounded, color: Colors.red.shade600),
                ),
                title: Text(
                  'Hapus Foto Profil',
                  style: TextStyle(color: Colors.red.shade700),
                ),
                onTap: () {
                  Navigator.pop(context);
                  _confirmAndDeleteAvatar();
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmAndDeleteAvatar() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Hapus Foto Profil',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        content: const Text('Apakah Anda yakin ingin menghapus foto profil?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() => _isDeletingPhoto = true);
    try {
      await _profileService.deleteAvatar();
      if (!mounted) return;
      setState(() => _avatarUrl = null);
      _showMessage('Foto profil berhasil dihapus', Colors.green);
    } catch (_) {
      if (!mounted) return;
      _showMessage('Gagal menghapus foto profil, silakan coba lagi', Colors.red);
    } finally {
      if (mounted) setState(() => _isDeletingPhoto = false);
    }
  }

  Future<void> _pickAndUploadAvatar(ImageSource source) async {
    final XFile? image = await _imagePicker.pickImage(
      source: source,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 85,
    );
    if (image == null) return;

    final bytes = await image.readAsBytes();
    final nameParts = image.name.toLowerCase().split('.');
    final ext = (nameParts.last == 'png') ? 'png' : 'jpg';

    if (!mounted) return;
    setState(() => _isUploadingPhoto = true);
    try {
      final url = await _profileService.uploadAvatar(bytes: bytes, extension: ext);
      if (!mounted) return;
      setState(() => _avatarUrl = url);
      _showMessage('Foto profil berhasil diperbarui', Colors.green);
    } catch (e) {
      _showMessage(ErrorHandler.getMessage(e), Colors.red);
    } finally {
      if (mounted) setState(() => _isUploadingPhoto = false);
    }
  }

  // ── Save profile ─────────────────────────────────────────────────────────────

  Future<void> _saveProfile() async {
    if (!_profileFormKey.currentState!.validate()) return;

    setState(() => _isSavingProfile = true);
    try {
      await _profileService.updateProfile(
        fullName: _nameCtrl.text,
        phoneNumber: _phoneCtrl.text,
        address: _addressCtrl.text,
      );
      if (!mounted) return;
      _showMessage('Profil berhasil diperbarui', Colors.green);
      Navigator.pop(context, true); // return true so ProfileTab refreshes
    } catch (e) {
      _showMessage(ErrorHandler.getMessage(e), Colors.red);
    } finally {
      if (mounted) setState(() => _isSavingProfile = false);
    }
  }

  // ── Change password ──────────────────────────────────────────────────────────

  Future<void> _savePassword() async {
    if (!_passwordFormKey.currentState!.validate()) return;

    final newPass = _newPassCtrl.text;
    final confirmPass = _confirmPassCtrl.text;

    if (newPass != confirmPass) {
      _showMessage('Password baru dan konfirmasi tidak sama', Colors.red);
      return;
    }
    if (newPass.length < 8) {
      _showMessage('Password baru minimal 8 karakter', Colors.red);
      return;
    }

    setState(() => _isSavingPassword = true);
    try {
      await _profileService.changePassword(
        oldPassword: _oldPassCtrl.text,
        newPassword: newPass,
      );
      if (!mounted) return;
      _oldPassCtrl.clear();
      _newPassCtrl.clear();
      _confirmPassCtrl.clear();
      _showMessage('Password berhasil diubah', Colors.green);
    } catch (e) {
      _showMessage(ErrorHandler.getMessage(e), Colors.red);
    } finally {
      if (mounted) setState(() => _isSavingPassword = false);
    }
  }

  // ── Build ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final department = widget.profile['department'] ?? '-';
    final position = widget.profile['position'] ?? '-';
    final leaveBalance = widget.profile['leave_balance'] ?? 0;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FB),
      appBar: AppBar(
        title: const Text(
          'Edit Profil',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        centerTitle: true,
        backgroundColor: const Color(0xFFF4F7FB),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Foto Profil ────────────────────────────────────────────────
                _sectionCard(
                  child: Column(
                    children: [
                      const Text(
                        'Foto Profil',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Center(
                        child: Stack(
                          children: [
                            Container(
                              width: 120,
                              height: 120,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.purple.shade200,
                                  width: 3,
                                ),
                              ),
                              child: ClipOval(
                                child: _photoIsBusy
                                    ? Container(
                                        color: Colors.purple.shade50,
                                        child: const Center(
                                          child: CircularProgressIndicator(),
                                        ),
                                      )
                                    : _avatarUrl != null && _avatarUrl!.isNotEmpty
                                    ? Image.network(
                                        _avatarUrl!,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, _, _) => _avatarPlaceholder(),
                                      )
                                    : _avatarPlaceholder(),
                              ),
                            ),
                            Positioned(
                              bottom: 2,
                              right: 2,
                              child: GestureDetector(
                                onTap: _photoIsBusy ? null : _showPhotoOptions,
                                child: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: Colors.purple,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white, width: 2.5),
                                  ),
                                  child: const Icon(
                                    Icons.camera_alt_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Ketuk ikon kamera untuk mengubah foto',
                        style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // ── Data Pribadi ───────────────────────────────────────────────
                const Text(
                  'Data Pribadi',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                _sectionCard(
                  child: Form(
                    key: _profileFormKey,
                    child: Column(
                      children: [
                        _editField(
                          controller: _nameCtrl,
                          label: 'Nama Lengkap',
                          icon: Icons.badge_rounded,
                          validator: (v) =>
                              (v == null || v.trim().isEmpty) ? 'Nama tidak boleh kosong' : null,
                        ),
                        const SizedBox(height: 14),
                        _editField(
                          controller: _phoneCtrl,
                          label: 'Nomor Telepon',
                          icon: Icons.phone_rounded,
                          keyboardType: TextInputType.phone,
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) return 'Nomor telepon tidak boleh kosong';
                            final digits = v.trim().replaceAll(RegExp(r'\D'), '');
                            if (digits.length < 10) return 'Nomor telepon minimal 10 digit';
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        _editField(
                          controller: _addressCtrl,
                          label: 'Alamat',
                          icon: Icons.location_on_rounded,
                          maxLines: 3,
                          validator: (v) =>
                              (v == null || v.trim().isEmpty) ? 'Alamat tidak boleh kosong' : null,
                        ),
                        const SizedBox(height: 20),
                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: ElevatedButton.icon(
                            onPressed: _isSavingProfile ? null : _saveProfile,
                            icon: _isSavingProfile
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.save_rounded),
                            label: Text(_isSavingProfile ? 'Menyimpan...' : 'Simpan Perubahan'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.purple,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                // ── Data dari HRD (read-only) ──────────────────────────────────
                const Text(
                  'Data dari HRD',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  'Field ini hanya dapat diubah oleh Admin/HRD.',
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 12),
                _sectionCard(
                  child: Column(
                    children: [
                      _readOnlyField(
                        label: 'Email',
                        value: _email,
                        icon: Icons.email_rounded,
                      ),
                      const SizedBox(height: 12),
                      _readOnlyField(
                        label: 'Departemen',
                        value: department,
                        icon: Icons.apartment_rounded,
                      ),
                      const SizedBox(height: 12),
                      _readOnlyField(
                        label: 'Jabatan',
                        value: position,
                        icon: Icons.work_rounded,
                      ),
                      const SizedBox(height: 12),
                      _readOnlyField(
                        label: 'Sisa Cuti',
                        value: '$leaveBalance Hari',
                        icon: Icons.beach_access_rounded,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // ── Ubah Password ──────────────────────────────────────────────
                const Text(
                  'Ubah Password',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                _sectionCard(
                  child: Form(
                    key: _passwordFormKey,
                    child: Column(
                      children: [
                        _passwordField(
                          controller: _oldPassCtrl,
                          label: 'Password Lama',
                          obscure: _obscureOld,
                          onToggle: () => setState(() => _obscureOld = !_obscureOld),
                          validator: (v) =>
                              (v == null || v.isEmpty) ? 'Masukkan password lama' : null,
                        ),
                        const SizedBox(height: 14),
                        _passwordField(
                          controller: _newPassCtrl,
                          label: 'Password Baru',
                          obscure: _obscureNew,
                          onToggle: () => setState(() => _obscureNew = !_obscureNew),
                          validator: (v) {
                            if (v == null || v.isEmpty) return 'Masukkan password baru';
                            if (v.length < 8) return 'Password baru minimal 8 karakter';
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        _passwordField(
                          controller: _confirmPassCtrl,
                          label: 'Konfirmasi Password Baru',
                          obscure: _obscureConfirm,
                          onToggle: () => setState(() => _obscureConfirm = !_obscureConfirm),
                          validator: (v) {
                            if (v == null || v.isEmpty) return 'Masukkan konfirmasi password';
                            if (v != _newPassCtrl.text) return 'Password baru dan konfirmasi tidak sama';
                            return null;
                          },
                        ),
                        const SizedBox(height: 20),
                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: OutlinedButton.icon(
                            onPressed: _isSavingPassword ? null : _savePassword,
                            icon: _isSavingPassword
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.lock_reset_rounded),
                            label: Text(_isSavingPassword ? 'Mengubah...' : 'Ubah Password'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.purple,
                              side: const BorderSide(color: Colors.purple),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Widget helpers ───────────────────────────────────────────────────────────

  Widget _avatarPlaceholder() {
    return Container(
      color: Colors.purple.shade50,
      child: Icon(Icons.person_rounded, size: 60, color: Colors.purple.shade300),
    );
  }

  Widget _sectionCard({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: child,
    );
  }

  Widget _editField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? Function(String?)? validator,
    TextInputType keyboardType = TextInputType.text,
    int maxLines = 1,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      validator: validator,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: Colors.purple.shade400),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Colors.purple, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Colors.red),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Colors.red, width: 1.8),
        ),
        filled: true,
        fillColor: Colors.grey.shade50,
      ),
    );
  }

  Widget _passwordField({
    required TextEditingController controller,
    required String label,
    required bool obscure,
    required VoidCallback onToggle,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: obscure,
      validator: validator,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(Icons.lock_rounded, color: Colors.purple.shade400),
        suffixIcon: IconButton(
          icon: Icon(
            obscure ? Icons.visibility_off_rounded : Icons.visibility_rounded,
            color: Colors.grey,
          ),
          onPressed: onToggle,
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Colors.purple, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Colors.red),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Colors.red, width: 1.8),
        ),
        filled: true,
        fillColor: Colors.grey.shade50,
      ),
    );
  }

  Widget _readOnlyField({
    required String label,
    required String value,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Icon(icon, color: Colors.grey.shade500, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      label,
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                    ),
                    const SizedBox(width: 5),
                    Icon(Icons.lock_rounded, size: 11, color: Colors.grey.shade400),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
