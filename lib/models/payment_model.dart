class PaymentData {
  final int requested;
  final int inserted;
  final String status;
  final String operation;

  PaymentData({
    required this.requested,
    required this.inserted,
    required this.status,
    required this.operation,
  });

  factory PaymentData.fromJson(Map<String, dynamic> json) {
    final data = json['data'] ?? {};
    return PaymentData(
      requested: data['requested'] ?? 0,
      inserted: data['inserted'] ?? 0,
      status: data['status'] ?? '',
      operation: data['operation'] ?? '',
    );
  }
}