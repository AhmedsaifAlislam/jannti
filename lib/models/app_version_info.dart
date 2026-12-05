class AppVersionInfo {
  final String versionName;
  final int versionCode;
  final int minSupportedVersionCode;
  final String title;
  final List<String> releaseNotes;
  final String apkUrl;
  final String? apkSha256;
  final String? webUrl;
  final bool forceUpdate;

  // Remote community metrics remain disabled until a verified source exists.
  final int? activeUsersBase;
  final bool activeUsersEnabled;
  final int activeUsersGrowthPerDay;

  const AppVersionInfo({
    required this.versionName,
    required this.versionCode,
    required this.minSupportedVersionCode,
    required this.title,
    required this.releaseNotes,
    required this.apkUrl,
    this.apkSha256,
    this.webUrl,
    this.forceUpdate = false,
    this.activeUsersBase,
    this.activeUsersEnabled = true,
    this.activeUsersGrowthPerDay = 0,
  });

  factory AppVersionInfo.fromJson(Map<String, dynamic> json) {
    return AppVersionInfo(
      versionName: json['version_name']?.toString() ?? '1.0.0',
      versionCode: json['version_code'] is int
          ? json['version_code'] as int
          : int.tryParse(json['version_code']?.toString() ?? '1') ?? 1,
      minSupportedVersionCode: json['min_supported_version_code'] is int
          ? json['min_supported_version_code'] as int
          : int.tryParse(
                  json['min_supported_version_code']?.toString() ?? '1',
                ) ??
                1,
      title: json['title']?.toString() ?? 'تحديث جديد مبارك لـ جنّتي ✨',
      releaseNotes:
          (json['release_notes'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      apkUrl: json['apk_url']?.toString() ?? '',
      apkSha256: json['apk_sha256']?.toString().toLowerCase(),
      webUrl: json['web_url']?.toString(),
      forceUpdate: json['force_update'] == true,
      activeUsersBase: json['active_users_base'] is int
          ? json['active_users_base'] as int
          : int.tryParse('${json['active_users_base']}'),
      activeUsersEnabled: json['active_users_enabled'] != false,
      activeUsersGrowthPerDay: json['active_users_growth_per_day'] is int
          ? json['active_users_growth_per_day'] as int
          : int.tryParse('${json['active_users_growth_per_day']}') ?? 0,
    );
  }

  bool get hasValidApkSha256 =>
      RegExp(r'^[a-f0-9]{64}.hasMatch(apkSha256 ?? '');

  Map<String, dynamic> toJson() {
    return {
      'version_name': versionName,
      'version_code': versionCode,
      'min_supported_version_code': minSupportedVersionCode,
      'title': title,
      'release_notes': releaseNotes,
      'apk_url': apkUrl,
      'apk_sha256': apkSha256,
      'web_url': webUrl,
      'force_update': forceUpdate,
      'active_users_base': activeUsersBase,
      'active_users_enabled': activeUsersEnabled,
      'active_users_growth_per_day': activeUsersGrowthPerDay,
    };
  }
}
).hasMatch(apkSha256 ?? '');

  Map<String, dynamic> toJson() {
    return {
      'version_name': versionName,
      'version_code': versionCode,
      'min_supported_version_code': minSupportedVersionCode,
      'title': title,
      'release_notes': releaseNotes,
      'apk_url': apkUrl,
      'apk_sha256': apkSha256,
      'web_url': webUrl,
      'force_update': forceUpdate,
      'active_users_base': activeUsersBase,
      'active_users_enabled': activeUsersEnabled,
      'active_users_growth_per_day': activeUsersGrowthPerDay,
    };
  }
}
