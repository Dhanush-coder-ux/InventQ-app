/// Supported custom field types matching the React customer/supplier/purchase custom fields API.
enum CustomFieldType {
  text,
  number,
  date,
  boolean,
  select;

  static CustomFieldType fromString(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'number':
      case 'numeric':
        return CustomFieldType.number;
      case 'date':
        return CustomFieldType.date;
      case 'boolean':
      case 'bool':
      case 'checkbox':
        return CustomFieldType.boolean;
      case 'select':
      case 'dropdown':
        return CustomFieldType.select;
      default:
        return CustomFieldType.text;
    }
  }

  String get apiValue => name;
}

/// Definition of a shop-level custom field for customers, suppliers, or purchases.
class CustomFieldDefinition {
  final String id;
  final String fieldName;
  final String labelName;
  final CustomFieldType type;
  final bool required;
  final bool visibleOnline;
  final bool hasValues;
  final List<String> options;
  final String defaultValue;

  const CustomFieldDefinition({
    required this.id,
    required this.fieldName,
    required this.labelName,
    this.type = CustomFieldType.text,
    this.required = false,
    this.visibleOnline = false,
    this.hasValues = false,
    this.options = const [],
    this.defaultValue = '',
  });

  CustomFieldDefinition copyWith({
    String? id,
    String? fieldName,
    String? labelName,
    CustomFieldType? type,
    bool? required,
    bool? visibleOnline,
    bool? hasValues,
    List<String>? options,
    String? defaultValue,
  }) {
    return CustomFieldDefinition(
      id: id ?? this.id,
      fieldName: fieldName ?? this.fieldName,
      labelName: labelName ?? this.labelName,
      type: type ?? this.type,
      required: required ?? this.required,
      visibleOnline: visibleOnline ?? this.visibleOnline,
      hasValues: hasValues ?? this.hasValues,
      options: options ?? this.options,
      defaultValue: defaultValue ?? this.defaultValue,
    );
  }

  factory CustomFieldDefinition.fromJson(Map<String, dynamic> json) {
    final rawOpts = json['options'];
    final parsedOpts = rawOpts is List
        ? rawOpts.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList()
        : (rawOpts is String
            ? rawOpts.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList()
            : const <String>[]);
    return CustomFieldDefinition(
      id: json['id'] as String? ?? '',
      fieldName: (json['field_name'] ?? json['fieldName'] ?? '') as String,
      labelName: (json['label_name'] ?? json['labelName'] ?? '') as String,
      type: CustomFieldType.fromString(json['type'] as String?),
      required: json['required'] as bool? ?? false,
      visibleOnline: (json['visible_online'] ?? json['visibleOnline']) as bool? ?? false,
      hasValues: (json['has_values'] ?? json['hasValues']) as bool? ?? false,
      options: parsedOpts,
      defaultValue: (json['default_value'] ?? json['defaultValue'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'field_name': fieldName,
        'label_name': labelName,
        'type': type.apiValue,
        'required': required,
        'visible_online': visibleOnline,
        'has_values': hasValues,
        if (options.isNotEmpty) 'options': options,
        if (defaultValue.trim().isNotEmpty) 'default_value': defaultValue.trim(),
      };
}

/// Value of a custom field stored for a specific customer.
class CustomFieldValue {
  final String fieldId;
  final String? label;
  final String value;

  const CustomFieldValue({
    required this.fieldId,
    this.label,
    required this.value,
  });

  CustomFieldValue copyWith({
    String? fieldId,
    String? label,
    String? value,
  }) {
    return CustomFieldValue(
      fieldId: fieldId ?? this.fieldId,
      label: label ?? this.label,
      value: value ?? this.value,
    );
  }

  factory CustomFieldValue.fromJson(Map<String, dynamic> json) {
    return CustomFieldValue(
      fieldId: (json['field_id'] ?? json['fieldId'] ?? '') as String,
      label: json['label'] as String?,
      value: (json['value'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'field_id': fieldId,
        if (label != null) 'label': label,
        'value': value,
      };
}
