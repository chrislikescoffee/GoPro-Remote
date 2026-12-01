class RememberedCamera {
  const RememberedCamera({
    required this.bleAddress,
    required this.name,
    this.wifiSsid = '',
    this.wifiPassword = '',
  });

  final String bleAddress;
  final String name;
  final String wifiSsid;
  final String wifiPassword;

  RememberedCamera copyWith({
    String? bleAddress,
    String? name,
    String? wifiSsid,
    String? wifiPassword,
  }) {
    return RememberedCamera(
      bleAddress: bleAddress ?? this.bleAddress,
      name: name ?? this.name,
      wifiSsid: wifiSsid ?? this.wifiSsid,
      wifiPassword: wifiPassword ?? this.wifiPassword,
    );
  }

  Map<String, dynamic> toJson() => {
        'bleAddress': bleAddress,
        'name': name,
        'wifiSsid': wifiSsid,
        'wifiPassword': wifiPassword,
      };

  factory RememberedCamera.fromJson(Map<String, dynamic> json) {
    return RememberedCamera(
      bleAddress: json['bleAddress']?.toString() ?? '',
      name: json['name']?.toString() ?? 'HERO5 Black',
      wifiSsid: json['wifiSsid']?.toString() ?? '',
      wifiPassword: json['wifiPassword']?.toString() ?? '',
    );
  }
}

class DiscoveredBleCamera {
  const DiscoveredBleCamera({
    required this.address,
    required this.name,
    required this.rssi,
  });

  final String address;
  final String name;
  final int rssi;
}
