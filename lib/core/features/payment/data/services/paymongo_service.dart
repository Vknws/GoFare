import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// PayMongo payment service for handling payment intents
///
/// This service integrates with PayMongo's Payment Intent API to process
/// payments through various channels including GCash, credit cards, and online banking.
class PayMongoService {
  static const String _baseUrl = 'https://api.paymongo.com/v1';

  String get _secretKey => dotenv.env['PAYMONGO_SECRET_KEY'] ?? '';
  String get _publicKey => dotenv.env['PAYMONGO_PUBLIC_KEY'] ?? '';

  /// Creates a payment intent for the specified amount
  ///
  /// [amount] - The amount to charge in pesos (multiply by 100 for centavos)
  /// [description] - Description of the payment
  /// [metadata] - Additional metadata for the payment
  Future<PayMongoPaymentIntent> createPaymentIntent({
    required double amount,
    required String description,
    Map<String, dynamic>? metadata,
  }) async {
    if (_secretKey.isEmpty) {
      throw Exception('PayMongo secret key not configured');
    }

    final url = Uri.parse('$_baseUrl/payment_intents');
    final headers = {
      'Content-Type': 'application/json',
      'Authorization': 'Basic ${base64Encode(utf8.encode('$_secretKey:'))}',
    };

    final body = {
      'data': {
        'attributes': {
          'amount': (amount * 100).round(), // Convert to centavos
          'currency': 'PHP',
          'description': description,
          'payment_method_allowed': [
            'gcash'
          ], // Required field for GCash payments
          'metadata': metadata ?? {},
        }
      }
    };

    try {
      final response =
          await http.post(url, headers: headers, body: jsonEncode(body));

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body);
        return PayMongoPaymentIntent.fromJson(data);
      } else {
        final error = jsonDecode(response.body);
        throw Exception(
            'PayMongo API Error: ${error['errors']?[0]?['detail'] ?? 'Unknown error'}');
      }
    } catch (e) {
      throw Exception('Failed to create payment intent: $e');
    }
  }

  /// Attaches a payment method to a payment intent
  ///
  /// [paymentIntentId] - The ID of the payment intent
  /// [paymentMethodId] - The ID of the payment method
  Future<PayMongoPaymentIntent> attachPaymentMethod({
    required String paymentIntentId,
    required String paymentMethodId,
    String? returnUrl,
  }) async {
    if (_secretKey.isEmpty) {
      throw Exception('PayMongo secret key not configured');
    }

    final url = Uri.parse('$_baseUrl/payment_intents/$paymentIntentId/attach');
    final headers = {
      'Content-Type': 'application/json',
      'Authorization': 'Basic ${base64Encode(utf8.encode('$_secretKey:'))}',
    };

    final body = {
      'data': {
        'attributes': {
          'payment_method': paymentMethodId,
          if (returnUrl != null) 'return_url': returnUrl,
        }
      }
    };

    try {
      final response =
          await http.post(url, headers: headers, body: jsonEncode(body));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return PayMongoPaymentIntent.fromJson(data);
      } else {
        final error = jsonDecode(response.body);
        throw Exception(
            'PayMongo API Error: ${error['errors']?[0]?['detail'] ?? 'Unknown error'}');
      }
    } catch (e) {
      throw Exception('Failed to attach payment method: $e');
    }
  }

  /// Retrieves a payment intent by ID
  ///
  /// [paymentIntentId] - The ID of the payment intent
  Future<PayMongoPaymentIntent> getPaymentIntent(String paymentIntentId) async {
    if (_secretKey.isEmpty) {
      throw Exception('PayMongo secret key not configured');
    }

    final url = Uri.parse('$_baseUrl/payment_intents/$paymentIntentId');
    final headers = {
      'Authorization': 'Basic ${base64Encode(utf8.encode('$_secretKey:'))}',
    };

    try {
      final response = await http.get(url, headers: headers);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return PayMongoPaymentIntent.fromJson(data);
      } else {
        final error = jsonDecode(response.body);
        throw Exception(
            'PayMongo API Error: ${error['errors']?[0]?['detail'] ?? 'Unknown error'}');
      }
    } catch (e) {
      throw Exception('Failed to get payment intent: $e');
    }
  }

  /// Creates a payment method for GCash
  ///
  /// [paymentIntentId] - The ID of the payment intent
  Future<PayMongoPaymentMethod> createGCashPaymentMethod(
      String paymentIntentId) async {
    if (_publicKey.isEmpty) {
      throw Exception('PayMongo public key not configured');
    }

    final url = Uri.parse('$_baseUrl/payment_methods');
    final headers = {
      'Content-Type': 'application/json',
      'Authorization': 'Basic ${base64Encode(utf8.encode('$_publicKey:'))}',
    };

    final body = {
      'data': {
        'attributes': {
          'type': 'gcash',
          'billing': {
            'name': 'Go Fare User',
            'email': 'user@gofare.com',
          }
        }
      }
    };

    try {
      final response =
          await http.post(url, headers: headers, body: jsonEncode(body));

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body);
        return PayMongoPaymentMethod.fromJson(data);
      } else {
        final error = jsonDecode(response.body);
        throw Exception(
            'PayMongo API Error: ${error['errors']?[0]?['detail'] ?? 'Unknown error'}');
      }
    } catch (e) {
      throw Exception('Failed to create GCash payment method: $e');
    }
  }
}

/// PayMongo Payment Intent model
class PayMongoPaymentIntent {
  final String id;
  final String type;
  final PayMongoPaymentIntentAttributes attributes;

  PayMongoPaymentIntent({
    required this.id,
    required this.type,
    required this.attributes,
  });

  factory PayMongoPaymentIntent.fromJson(Map<String, dynamic> json) {
    return PayMongoPaymentIntent(
      id: json['data']['id'],
      type: json['data']['type'],
      attributes:
          PayMongoPaymentIntentAttributes.fromJson(json['data']['attributes']),
    );
  }
}

/// PayMongo Payment Intent attributes
class PayMongoPaymentIntentAttributes {
  final int amount;
  final String currency;
  final String status;
  final String? description;
  final Map<String, dynamic>? metadata;
  final String? clientKey;
  final String? nextAction;
  final String? redirectUrl;
  final String? returnUrl;

  PayMongoPaymentIntentAttributes({
    required this.amount,
    required this.currency,
    required this.status,
    this.description,
    this.metadata,
    this.clientKey,
    this.nextAction,
    this.redirectUrl,
    this.returnUrl,
  });

  factory PayMongoPaymentIntentAttributes.fromJson(Map<String, dynamic> json) {
    return PayMongoPaymentIntentAttributes(
      amount: json['amount'],
      currency: json['currency'],
      status: json['status'],
      description: json['description'],
      metadata: json['metadata'],
      clientKey: json['client_key'],
      nextAction: json['next_action']?['type'],
      redirectUrl: json['next_action']?['redirect']?['url'],
      returnUrl: json['next_action']?['redirect']?['return_url'],
    );
  }

  /// Get amount in pesos (converted from centavos)
  double get amountInPesos => amount / 100.0;
}

/// PayMongo Payment Method model
class PayMongoPaymentMethod {
  final String id;
  final String type;
  final PayMongoPaymentMethodAttributes attributes;

  PayMongoPaymentMethod({
    required this.id,
    required this.type,
    required this.attributes,
  });

  factory PayMongoPaymentMethod.fromJson(Map<String, dynamic> json) {
    return PayMongoPaymentMethod(
      id: json['data']['id'],
      type: json['data']['type'],
      attributes:
          PayMongoPaymentMethodAttributes.fromJson(json['data']['attributes']),
    );
  }
}

/// PayMongo Payment Method attributes
class PayMongoPaymentMethodAttributes {
  final String type;
  final Map<String, dynamic>? billing;
  final String? status;

  PayMongoPaymentMethodAttributes({
    required this.type,
    this.billing,
    this.status,
  });

  factory PayMongoPaymentMethodAttributes.fromJson(Map<String, dynamic> json) {
    return PayMongoPaymentMethodAttributes(
      type: json['type'],
      billing: json['billing'],
      status: json['status'],
    );
  }
}
