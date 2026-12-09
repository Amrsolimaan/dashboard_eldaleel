import 'package:equatable/equatable.dart';

sealed class GenerateState extends Equatable {
  const GenerateState();

  @override
  List<Object?> get props => [];
}

class GenerateInitial extends GenerateState {
  const GenerateInitial();
}

class GenerateLoading extends GenerateState {
  const GenerateLoading();
}

class GenerateSuccess extends GenerateState {
  final String key;
  final DateTime? expiresAt;
  final String? customerName;
  final String? customerPhone;
  final String? licenseId;
  final String? permissionsWarning;

  /// Non-blocking notice when the replaced license's customer data differs
  /// from this one's (null when none / not a replacement).
  final String? replacementWarning;

  const GenerateSuccess({
    required this.key,
    this.expiresAt,
    this.customerName,
    this.customerPhone,
    this.licenseId,
    this.permissionsWarning,
    this.replacementWarning,
  });

  @override
  List<Object?> get props => [
        key,
        expiresAt,
        customerName,
        customerPhone,
        licenseId,
        permissionsWarning,
        replacementWarning,
      ];
}

class GenerateError extends GenerateState {
  final String message;

  const GenerateError(this.message);

  @override
  List<Object?> get props => [message];
}
