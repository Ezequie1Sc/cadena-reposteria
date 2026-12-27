/// Validaciones alineadas exactamente con los esquemas Pydantic del backend V3.2.
abstract final class AppValidators {
  static final RegExp _emailRegex = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
  static final RegExp _phoneRegex = RegExp(r'^\+?[0-9 ()-]{10,20}$');
  static final RegExp _addressPhoneRegex = RegExp(r'^\+?[0-9 ()-]{7,20}$');
  static final RegExp _postalCodeRegex = RegExp(r'^[0-9]{5}$');
  static final RegExp _commonPasswordPattern =
      RegExp(r'^(password|contraseña|admin|qwerty)[\d\W_]*$');

  static const Set<String> _commonPasswords = {
    'passwordpassword',
    'password12345678',
    'qwertyuiopasdfgh',
    '123456789012345',
    '1234567890123456',
    'iloveyouiloveyou',
    'administrador123',
    'contraseña123456',
    'letmeinletmeinletmein',
  };

  static String? requiredField(String? value, {String label = 'Este campo'}) {
    if (value == null || value.trim().isEmpty) {
      return '$label es obligatorio.';
    }
    return null;
  }

  static String? email(String? value) {
    final text = value?.trim().toLowerCase() ?? '';
    if (text.isEmpty) return 'Ingresa tu correo electrónico.';
    if (text.length > 254 || !_emailRegex.hasMatch(text)) {
      return 'Ingresa un correo electrónico válido.';
    }
    return null;
  }

  static String? optionalRegistrationPhone(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    if (text.length < 10 || text.length > 20 || !_phoneRegex.hasMatch(text)) {
      return 'Ingresa un teléfono de 10 a 20 caracteres.';
    }
    return null;
  }

  static String? addressPhone(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Ingresa un teléfono de contacto.';
    if (!_addressPhoneRegex.hasMatch(text)) {
      return 'Ingresa un teléfono válido (7 a 20 caracteres).';
    }
    return null;
  }

  static String? postalCode(String? value) {
    final text = value?.trim() ?? '';
    if (!_postalCodeRegex.hasMatch(text)) {
      return 'El código postal debe tener 5 dígitos.';
    }
    return null;
  }

  /// Política de clientes en FastAPI (`CustomerNewPassword`): 8 a 128
  /// caracteres, >= 3 distintos, no común ni secuencia numérica. Sin reglas de
  /// mayúsculas, números o símbolos. La app móvil solo opera cuentas CLIENTE;
  /// el personal conserva 15 caracteres en el backend.
  static const int newPasswordMinLength = 8;

  static const Set<String> _commonShortPasswords = {
    '12345678',
    '123456789',
    '1234567890',
    '87654321',
    'password',
    'password1',
    'contraseña',
    'qwertyui',
    'qwerty123',
    'iloveyou',
    '11111111',
    '00000000',
    'abcd1234',
    'admin123',
    'dulcegestion',
    'abc12345',
  };

  static final String _digitsUp = '0123456789' * 13;
  static final String _digitsDown = '9876543210' * 13;

  static bool _isDigitSequence(String value) =>
      RegExp(r'^\d+$').hasMatch(value) &&
      (_digitsUp.contains(value) || _digitsDown.contains(value));

  static String? newPassword(String? value) {
    final text = value ?? '';
    if (text.length < newPasswordMinLength) {
      return 'Usa al menos $newPasswordMinLength caracteres.';
    }
    if (text.length > 128) return 'Usa como máximo 128 caracteres.';
    final folded = text.trim().toLowerCase();
    final uniqueChars = folded.split('').toSet().length;
    if (uniqueChars < 3 ||
        _commonPasswords.contains(folded) ||
        _commonShortPasswords.contains(folded) ||
        _isDigitSequence(folded) ||
        _commonPasswordPattern.hasMatch(folded)) {
      return 'Elige una frase o contraseña menos común.';
    }
    return null;
  }

  static String? loginPassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Ingresa tu contraseña.';
    }
    return null;
  }

  static String? confirmPassword(String? value, String original) {
    if (value == null || value.isEmpty) {
      return 'Confirma tu contraseña.';
    }
    if (value != original) {
      return 'Las contraseñas no coinciden.';
    }
    return null;
  }

  static String? reference(String? value) {
    final text = value?.trim() ?? '';
    if (text.length < 3 || text.length > 255) {
      return 'Ingresa una referencia válida (mínimo 3 caracteres).';
    }
    return null;
  }
}
