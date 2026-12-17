double? _doubleValue(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '');
}

int? _intValue(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '');
}

DateTime? _dateValue(Object? value) =>
    value == null ? null : DateTime.tryParse(value.toString());

class EfataDriverEarnings {
  const EfataDriverEarnings({
    required this.completedJobs,
    required this.lifetimeEarned,
    required this.paidDirectly,
    required this.driverPaymentPending,
    required this.efataCollected,
    required this.efataPending,
    required this.thisMonth,
    required this.reservedPayouts,
    required this.paidOut,
    required this.withdrawable,
    required this.minimumWithdrawal,
  });

  final int completedJobs;
  final double lifetimeEarned;
  final double paidDirectly;
  final double driverPaymentPending;
  final double efataCollected;
  final double efataPending;
  final double thisMonth;
  final double reservedPayouts;
  final double paidOut;
  final double withdrawable;
  final double minimumWithdrawal;

  factory EfataDriverEarnings.fromJson(Map<String, dynamic> json) =>
      EfataDriverEarnings(
        completedJobs: _intValue(json['completedJobs']) ?? 0,
        lifetimeEarned: _doubleValue(json['lifetimeEarned']) ?? 0,
        paidDirectly: _doubleValue(json['paidDirectly']) ?? 0,
        driverPaymentPending: _doubleValue(json['driverPaymentPending']) ?? 0,
        efataCollected: _doubleValue(json['efataCollected']) ?? 0,
        efataPending: _doubleValue(json['efataPending']) ?? 0,
        thisMonth: _doubleValue(json['thisMonth']) ?? 0,
        reservedPayouts: _doubleValue(json['reservedPayouts']) ?? 0,
        paidOut: _doubleValue(json['paidOut']) ?? 0,
        withdrawable: _doubleValue(json['withdrawable']) ?? 0,
        minimumWithdrawal: _doubleValue(json['minimumWithdrawal']) ?? 1000,
      );
}

class EfataAccount {
  const EfataAccount({
    required this.uid,
    required this.email,
    required this.role,
    required this.displayName,
    required this.accountStatus,
    required this.emailVerified,
    required this.profileCompleted,
    this.phone,
    this.photoUrl,
    this.preferences = const {},
    this.customerProfile,
    this.driverProfile,
  });

  final String uid;
  final String email;
  final String role;
  final String displayName;
  final String accountStatus;
  final bool emailVerified;
  final bool profileCompleted;
  final String? phone;
  final String? photoUrl;
  final Map<String, dynamic> preferences;
  final Map<String, dynamic>? customerProfile;
  final Map<String, dynamic>? driverProfile;

  factory EfataAccount.fromJson(Map<String, dynamic> json) => EfataAccount(
    uid: json['uid']?.toString() ?? '',
    email: json['email']?.toString() ?? '',
    role: json['role']?.toString() ?? '',
    displayName: json['displayName']?.toString() ?? '',
    accountStatus: json['accountStatus']?.toString() ?? '',
    emailVerified: json['emailVerified'] == true,
    profileCompleted: json['profileCompleted'] == true,
    phone: json['phone']?.toString(),
    photoUrl: json['photoUrl']?.toString(),
    preferences:
        (json['preferences'] as Map?)?.cast<String, dynamic>() ?? const {},
    customerProfile: (json['customerProfile'] as Map?)?.cast<String, dynamic>(),
    driverProfile: (json['driverProfile'] as Map?)?.cast<String, dynamic>(),
  );
}

class EfataRideOption {
  const EfataRideOption({
    required this.rideClass,
    required this.name,
    required this.fare,
    required this.nearbyDrivers,
    required this.seats,
    this.pickupSeconds,
    this.originalFare,
    this.discountPercent = 0,
    this.search = 'none',
    this.searchRadiusKm,
  });

  final String rideClass;
  final String name;
  final double fare;
  final double? originalFare;
  final int discountPercent;
  final int? pickupSeconds;
  final int nearbyDrivers;
  final int seats;
  final String search;
  final int? searchRadiusKm;

  EfataRideOption copyWith({
    int? nearbyDrivers,
    String? search,
    int? searchRadiusKm,
  }) => EfataRideOption(
    rideClass: rideClass,
    name: name,
    fare: fare,
    originalFare: originalFare,
    discountPercent: discountPercent,
    pickupSeconds: pickupSeconds,
    nearbyDrivers: nearbyDrivers ?? this.nearbyDrivers,
    seats: seats,
    search: search ?? this.search,
    searchRadiusKm: searchRadiusKm ?? this.searchRadiusKm,
  );

  String get availabilityLabel {
    if (nearbyDrivers == 0) return 'Busy · no eligible drivers in your state';
    if (search == 'statewide')
      return '$nearbyDrivers available across your state';
    return '$nearbyDrivers available within ${searchRadiusKm ?? 35} km';
  }

  bool get isBusy => nearbyDrivers == 0;

  factory EfataRideOption.fromJson(Map<String, dynamic> json) =>
      EfataRideOption(
        rideClass: json['rideClass']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        fare: _doubleValue(json['fare']) ?? 0,
        originalFare: _doubleValue(json['originalFare']),
        discountPercent: _intValue(json['discountPercent']) ?? 0,
        pickupSeconds: _intValue(json['pickupSeconds']),
        nearbyDrivers: _intValue(json['nearbyDrivers']) ?? 0,
        seats: _intValue(json['seats']) ?? 4,
        search: json['search']?.toString() ?? 'none',
        searchRadiusKm: _intValue(json['searchRadiusKm']),
      );
}

class EfataRideAvailability {
  const EfataRideAvailability({
    required this.search,
    required this.driverCount,
    this.radiusKm,
    this.vehicles = const [],
  });

  final List<Map<String, dynamic>> vehicles;
  final String search;
  final int driverCount;
  final int? radiusKm;

  factory EfataRideAvailability.fromJson(Map<String, dynamic> json) =>
      EfataRideAvailability(
        search: json['search']?.toString() ?? 'none',
        driverCount: _intValue(json['driverCount']) ?? 0,
        radiusKm: _intValue(json['radiusKm']),
        vehicles: (json['vehicles'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .toList(),
      );
}

class EfataRideQuote {
  const EfataRideQuote({
    required this.id,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.options,
  });

  final String id;
  final int distanceMeters;
  final int durationSeconds;
  final List<EfataRideOption> options;

  factory EfataRideQuote.fromJson(Map<String, dynamic> json) => EfataRideQuote(
    id: json['id']?.toString() ?? '',
    distanceMeters: _intValue(json['distanceMeters']) ?? 0,
    durationSeconds: _intValue(json['durationSeconds']) ?? 0,
    options: (json['options'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => EfataRideOption.fromJson(item.cast<String, dynamic>()))
        .toList(growable: false),
  );
}

class EfataOrder {
  const EfataOrder({
    required this.id,
    required this.status,
    required this.pickup,
    required this.dropoff,
    required this.item,
    required this.vehicleType,
    required this.paymentMethod,
    required this.amount,
    required this.unreadForCustomer,
    required this.unreadForDriver,
    this.legacyId,
    this.pickupLat,
    this.pickupLng,
    this.dropoffLat,
    this.dropoffLng,
    this.paymentStatus,
    this.scheduledFor,
    this.distanceMeters,
    this.durationSeconds,
    this.lastMessage,
    this.lastMessageAt,
    this.createdAt,
    this.updatedAt,
    this.acceptedAt,
    this.startedAt,
    this.completedAt,
  });

  final String id;
  final String? legacyId;
  final String status;
  final String pickup;
  final double? pickupLat;
  final double? pickupLng;
  final String dropoff;
  final double? dropoffLat;
  final double? dropoffLng;
  final String item;
  final String vehicleType;
  final String paymentMethod;
  final String? paymentStatus;
  final double amount;
  final DateTime? scheduledFor;
  final int? distanceMeters;
  final int? durationSeconds;
  final int unreadForCustomer;
  final int unreadForDriver;
  final String? lastMessage;
  final DateTime? lastMessageAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? acceptedAt;
  final DateTime? startedAt;
  final DateTime? completedAt;

  factory EfataOrder.fromJson(Map<String, dynamic> json) => EfataOrder(
    id: json['id']?.toString() ?? '',
    legacyId: json['legacyId']?.toString(),
    status: json['status']?.toString() ?? '',
    pickup: json['pickup']?.toString() ?? '',
    pickupLat: _doubleValue(json['pickupLat']),
    pickupLng: _doubleValue(json['pickupLng']),
    dropoff: json['dropoff']?.toString() ?? '',
    dropoffLat: _doubleValue(json['dropoffLat']),
    dropoffLng: _doubleValue(json['dropoffLng']),
    item: json['item']?.toString() ?? '',
    vehicleType: json['vehicleType']?.toString() ?? '',
    paymentMethod: json['paymentMethod']?.toString() ?? '',
    paymentStatus: json['paymentStatus']?.toString(),
    amount: _doubleValue(json['amount']) ?? 0,
    scheduledFor: _dateValue(json['scheduledFor']),
    distanceMeters: _intValue(json['distanceMeters']),
    durationSeconds: _intValue(json['durationSeconds']),
    unreadForCustomer: _intValue(json['unreadForCustomer']) ?? 0,
    unreadForDriver: _intValue(json['unreadForDriver']) ?? 0,
    lastMessage: json['lastMessage']?.toString(),
    lastMessageAt: _dateValue(json['lastMessageAt']),
    createdAt: _dateValue(json['createdAt']),
    updatedAt: _dateValue(json['updatedAt']),
    acceptedAt: _dateValue(json['acceptedAt']),
    startedAt: _dateValue(json['startedAt']),
    completedAt: _dateValue(json['completedAt']),
  );

  Map<String, dynamic> toLegacyMap() => {
    'pickup': pickup,
    'pickupLat': pickupLat,
    'pickupLng': pickupLng,
    'dropoff': dropoff,
    'dropoffLat': dropoffLat,
    'dropoffLng': dropoffLng,
    'item': item,
    'vehicleType': vehicleType,
    'paymentMethod': paymentMethod,
    'paymentStatus': paymentStatus,
    'price': amount,
    'amount': amount,
    'status': status,
    'scheduledPickupAt': scheduledFor,
    'distanceMeters': distanceMeters,
    'durationSeconds': durationSeconds,
    'unreadForCustomer': unreadForCustomer,
    'unreadForDriver': unreadForDriver,
    'lastMessage': lastMessage,
    'lastMessageAt': lastMessageAt,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'acceptedAt': acceptedAt,
    'startedAt': startedAt,
    'completedAt': completedAt,
  };
}

class EfataOrderPage {
  const EfataOrderPage({required this.orders, this.nextPage});

  final List<EfataOrder> orders;
  final int? nextPage;

  factory EfataOrderPage.fromJson(Map<String, dynamic> json) => EfataOrderPage(
    orders: (json['orders'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => EfataOrder.fromJson(item.cast<String, dynamic>()))
        .toList(growable: false),
    nextPage: _intValue(json['nextPage']),
  );
}

class EfataMessage {
  const EfataMessage({
    required this.id,
    required this.senderRole,
    required this.body,
    this.senderName,
    this.createdAt,
  });

  final String id;
  final String senderRole;
  final String body;
  final String? senderName;
  final DateTime? createdAt;

  factory EfataMessage.fromJson(Map<String, dynamic> json) => EfataMessage(
    id: json['id']?.toString() ?? '',
    senderRole: json['senderRole']?.toString() ?? '',
    body: json['body']?.toString() ?? '',
    senderName: json['senderName']?.toString(),
    createdAt: _dateValue(json['createdAt']),
  );
}

class EfataMessagePage {
  const EfataMessagePage({required this.messages, this.nextPage});

  final List<EfataMessage> messages;
  final int? nextPage;

  factory EfataMessagePage.fromJson(Map<String, dynamic> json) =>
      EfataMessagePage(
        messages: (json['messages'] as List? ?? const [])
            .whereType<Map>()
            .map((item) => EfataMessage.fromJson(item.cast<String, dynamic>()))
            .toList(growable: false),
        nextPage: _intValue(json['nextPage']),
      );
}

class EfataDriverTracking {
  const EfataDriverTracking({
    required this.lat,
    required this.lng,
    this.heading,
    this.updatedAt,
    this.isOnline,
  });

  final double lat;
  final double lng;
  final double? heading;
  final DateTime? updatedAt;
  final bool? isOnline;

  factory EfataDriverTracking.fromJson(Map<String, dynamic> json) =>
      EfataDriverTracking(
        lat: _doubleValue(json['lat']) ?? 0,
        lng: _doubleValue(json['lng']) ?? 0,
        heading: _doubleValue(json['heading']),
        updatedAt: _dateValue(json['updatedAt']),
        isOnline: json['isOnline'] as bool?,
      );
}
