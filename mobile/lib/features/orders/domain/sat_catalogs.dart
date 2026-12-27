/// Catálogos del SAT para CFDI 4.0 usados en la solicitud de factura.
///
/// Fuente: Anexo 20 (catálogos `c_RegimenFiscal` y `c_UsoCFDI`). Solo se
/// incluyen claves compatibles con las validaciones del backend
/// (`regimen_fiscal`: tres dígitos; `uso_cfdi`: una letra y dos dígitos).
/// La aplicabilidad a persona física (F) o moral (M) sigue el catálogo; la
/// validación fiscal definitiva corresponde al emisor.
class SatOption {
  const SatOption(
    this.code,
    this.description, {
    this.physical = true,
    this.moral = true,
  });

  final String code;
  final String description;
  final bool physical;
  final bool moral;

  bool appliesTo(String personType) => personType == 'MORAL' ? moral : physical;

  String get label => '$code · $description';
}

abstract final class SatCatalogs {
  static const List<SatOption> taxRegimes = [
    SatOption('601', 'General de Ley Personas Morales', physical: false),
    SatOption(
      '603',
      'Personas Morales con Fines no Lucrativos',
      physical: false,
    ),
    SatOption(
      '605',
      'Sueldos y Salarios e Ingresos Asimilados a Salarios',
      moral: false,
    ),
    SatOption('606', 'Arrendamiento', moral: false),
    SatOption(
      '607',
      'Régimen de Enajenación o Adquisición de Bienes',
      moral: false,
    ),
    SatOption('608', 'Demás ingresos', moral: false),
    SatOption(
      '610',
      'Residentes en el Extranjero sin Establecimiento Permanente en México',
    ),
    SatOption(
      '611',
      'Ingresos por Dividendos (socios y accionistas)',
      moral: false,
    ),
    SatOption(
      '612',
      'Personas Físicas con Actividades Empresariales y Profesionales',
      moral: false,
    ),
    SatOption('614', 'Ingresos por intereses', moral: false),
    SatOption(
      '615',
      'Régimen de los ingresos por obtención de premios',
      moral: false,
    ),
    SatOption('616', 'Sin obligaciones fiscales', moral: false),
    SatOption(
      '620',
      'Sociedades Cooperativas de Producción que optan por diferir sus '
          'ingresos',
      physical: false,
    ),
    SatOption('621', 'Incorporación Fiscal', moral: false),
    SatOption(
      '622',
      'Actividades Agrícolas, Ganaderas, Silvícolas y Pesqueras',
      physical: false,
    ),
    SatOption('623', 'Opcional para Grupos de Sociedades', physical: false),
    SatOption('624', 'Coordinados', physical: false),
    SatOption(
      '625',
      'Régimen de las Actividades Empresariales con ingresos a través de '
          'Plataformas Tecnológicas',
      moral: false,
    ),
    SatOption('626', 'Régimen Simplificado de Confianza'),
  ];

  static const List<SatOption> cfdiUses = [
    SatOption('G01', 'Adquisición de mercancías'),
    SatOption('G02', 'Devoluciones, descuentos o bonificaciones'),
    SatOption('G03', 'Gastos en general'),
    SatOption('I01', 'Construcciones'),
    SatOption('I02', 'Mobiliario y equipo de oficina por inversiones'),
    SatOption('I03', 'Equipo de transporte'),
    SatOption('I04', 'Equipo de cómputo y accesorios'),
    SatOption('I05', 'Dados, troqueles, moldes, matrices y herramental'),
    SatOption('I06', 'Comunicaciones telefónicas'),
    SatOption('I07', 'Comunicaciones satelitales'),
    SatOption('I08', 'Otra maquinaria y equipo'),
    SatOption(
      'D01',
      'Honorarios médicos, dentales y gastos hospitalarios',
      moral: false,
    ),
    SatOption(
      'D02',
      'Gastos médicos por incapacidad o discapacidad',
      moral: false,
    ),
    SatOption('D03', 'Gastos funerales', moral: false),
    SatOption('D04', 'Donativos', moral: false),
    SatOption(
      'D05',
      'Intereses reales efectivamente pagados por créditos hipotecarios '
          '(casa habitación)',
      moral: false,
    ),
    SatOption('D06', 'Aportaciones voluntarias al SAR', moral: false),
    SatOption('D07', 'Primas por seguros de gastos médicos', moral: false),
    SatOption(
      'D08',
      'Gastos de transportación escolar obligatoria',
      moral: false,
    ),
    SatOption(
      'D09',
      'Depósitos en cuentas para el ahorro, primas que tengan como base '
          'planes de pensiones',
      moral: false,
    ),
    SatOption(
      'D10',
      'Pagos por servicios educativos (colegiaturas)',
      moral: false,
    ),
    SatOption('S01', 'Sin efectos fiscales'),
  ];

  static List<SatOption> regimesFor(String personType) =>
      taxRegimes.where((o) => o.appliesTo(personType)).toList();

  static List<SatOption> usesFor(String personType) =>
      cfdiUses.where((o) => o.appliesTo(personType)).toList();

  static SatOption? find(List<SatOption> options, String code) =>
      options.where((o) => o.code == code).firstOrNull;
}
