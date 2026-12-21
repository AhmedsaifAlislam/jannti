import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flutter_gl_flutterflow/flutter_gl.dart';
import 'package:three_dart_flutterflow/three_dart.dart' as three;
import 'package:three_dart_jsm_flutterflow/three_dart_jsm.dart' as three_jsm;

import '../models/reward_type.dart';
import '../services/spiritual_audio_service.dart';
import '../services/storage_service.dart';
import '../three/asset_map.dart';
import '../three/archipelago_layout.dart';
import '../three/archipelago_style.dart';
import '../three/celestial_river.dart';
import '../three/celestial_river_route.dart';
import '../three/river_ground_tessellator.dart';
import '../three/day_palette.dart';
import '../three/ground_texture.dart';
import '../three/model_evolution.dart';
import '../three/model_fit.dart';
import '../three/model_sway.dart';
import '../three/model_texture.dart';
import '../three/main_island_style.dart';
import '../three/main_island_ground.dart';
import '../three/meadow_vegetation.dart';
import '../three/jannati_terrain_core.dart';
import '../three/jannati_terrain_edit_layer.dart';
import '../three/jannati_terrain_world.dart';
import '../three/jannati_hydrology_profile.dart';
import '../three/jannati_hydrology_field.dart';
import '../three/jannati_terrain_shell.dart';
import '../three/main_island_terrain_profile.dart';
import '../three/meadow_asset_strategy.dart';
import '../three/nature_layout.dart';
import '../three/meadow_path_geometry.dart';
import '../three/procedural_paradise_prototype.dart';
import '../utils/garden_assets.dart';
import '../utils/number_formatter.dart';
import '../widgets/paradise_loader.dart';

const String _productionBuildNumber = String.fromEnvironment(
  'PRODUCTION_BUILD_NUMBER',
  defaultValue: 'LOCAL',
);
const String _productionCommit = String.fromEnvironment(
  'PRODUCTION_COMMIT',
  defaultValue: 'LOCAL',
);

const String _prototypeBuildNumber = String.fromEnvironment(
  'PROTOTYPE_BUILD_NUMBER',
  defaultValue: 'LOCAL',
);

String _prototypeBuildLabel() => 'BETA #$_prototypeBuildNumber';
String _productionBuildLabel() => 'PROD #$_productionBuildNumber';

String _prototypeModelAssetPath(String path) {
  // three_dart's FileLoader adds the Flutter Web "assets/" prefix itself.
  // Passing "assets/assets/..." here would therefore create a triple prefix.
  // Keep the pubspec path unchanged on every platform.
  return path;
}

class _AnimatedModel {
  final three.Object3D mesh;
  final int bornAt;
  final RewardType type;
  int tier;

  /// ٠ = الموديل الأساسي، ١ = تكبير، ٢ = تكبير + لون.
  int stage;

  /// التكبير الإضافي فوق ارتفاع التير (١٫٠٥ … ١٫٢٥).
  double scaleMultiplier;

  /// لون المرحلة الثانية، أو null للمظهر الطبيعي.
  int? tint;

  /// اللون المطبّق فعلًا على [modelChild]، حتى لا نكرّر المزج عند تغيّر
  /// التكبير وحده.
  int? appliedTint;

  /// زينة مؤقتة: تُوسم بحلقة ذهبية وتُحذف عند انتهاء [expiresAt].
  final bool isDecor;
  final int? expiresAt;

  /// الطفل الذي يحمل الموديل نفسه (إجرائي ثم GLB). للمجموعة أطفال آخرون
  /// (الظل وكومة التراب)، فنحتاج مرجعًا مباشرًا لنعرف ما نستبدله عند الترقية.
  three.Object3D? modelChild;

  /// هل [modelChild] نسخة GLB حقيقية؟ نعرفها لنُعيد ضبط المقاس بدل إعادة البناء.
  bool glbActive = false;
  int glbTier = 0;

  /// مراجع الزينة الأرضية، لتُعاد مقاساتها مع نمو المرحلة.
  three.Object3D? shadowChild;
  three.Object3D? moundChild;
  three.Object3D? decorRing;

  /// رقم يتغيّر مع كل إعادة تصميم، فيُلغي تحميل GLB القديم.
  int revision = 0;

  /// سجل الحفظ المقابل لهذا الموديل (null للنماذج العرضية).
  _SavedEntry? entry;

  _AnimatedModel(
    this.mesh,
    this.bornAt,
    this.type, {
    this.tier = 1,
    this.stage = 0,
    this.scaleMultiplier = 1.0,
    this.tint,
    this.isDecor = false,
    this.expiresAt,
  });
}

/// وميض ذهبي قصير يُطلق عند ارتقاء نوع من المكافآت إلى مرحلة أعلى.
/// الجزيئات تشترك في مادة واحدة، فتخفت كلها معًا — وهي كل ما نحتاجه هنا.
class _GoldBurst {
  final three.Group group;
  final List<three.Vector3> velocities;
  final three.MeshBasicMaterial material;
  final int bornAt;
  _GoldBurst(this.group, this.velocities, this.material, this.bornAt);
}

/// 🎬 محطة من محطات جولة الكاميرا السينمائية في الفردوس.
class _CinematicWaypoint {
  final three.Vector3 cameraPos;
  final three.Vector3 lookTarget;
  final String label;

  const _CinematicWaypoint({
    required this.cameraPos,
    required this.lookTarget,
    required this.label,
  });
}

class _SavedEntry {
  final RewardType type;
  final double x;
  final double y;
  final double z;
  int tier;
  int stage;
  final bool isDecor;
  final int? expiresAt;

  _SavedEntry(
    this.type,
    this.x,
    this.y,
    this.z, {
    this.tier = 1,
    this.stage = 0,
    this.isDecor = false,
    this.expiresAt,
  });

  Map<String, dynamic> toJson() => {
    'type': type.name,
    'x': x,
    'y': y,
    'z': z,
    'tier': tier,
    'stage': stage,
    if (isDecor) 'decor': true,
    if (expiresAt != null) 'expiresAt': expiresAt,
  };

  static _SavedEntry fromJson(Map<String, dynamic> m) => _SavedEntry(
    RewardType.values.byName(m['type'] as String),
    (m['x'] as num).toDouble(),
    (m['y'] as num).toDouble(),
    (m['z'] as num).toDouble(),
    tier: (m['tier'] as num?)?.toInt() ?? 1,
    stage: (m['stage'] as num?)?.toInt() ?? 0,
    isDecor: m['decor'] == true,
    expiresAt: (m['expiresAt'] as num?)?.toInt(),
  );
}

class Jannati3DScreen extends StatefulWidget {
  const Jannati3DScreen({super.key, this.embedded = false, this.onExit, this.prototypeMode = false});

  /// عند التضمين تُعرض الشاشة كتبويب داخل [HomeScreen] بدل مسار مستقل:
  /// لا `Scaffold` ثانٍ ولا `Navigator.pop`، والخروج يعود للرئيسية عبر [onExit].
  final bool embedded;

  /// زر الرجوع في الشريط العلوي عند التضمين. يُتجاهل في المسار المستقل.
  final VoidCallback? onExit;

  /// Opens the isolated procedural prototype without loading production assets.
  final bool prototypeMode;

  @override
  State<Jannati3DScreen> createState() => _Jannati3DScreenState();
}

class _Jannati3DScreenState extends State<Jannati3DScreen>
    with SingleTickerProviderStateMixin {
  final StorageService _storage = StorageService();
  late FlutterGlPlugin _three3dRender;
  three.WebGLRenderer? _renderer;
  double _width = 800;
  double _height = 600;
  Size? _screenSize;
  late three.Scene _scene;
  late three.Camera _camera;
  double get _dpr => kIsWeb ? View.of(context).devicePixelRatio.clamp(1.0, 1.35).toDouble() : 1.0;
  bool _disposed = false;
  bool _loaded = false;
  final Stopwatch _startupClock = Stopwatch()..start();
  bool _firstFlutterFrameLogged = false;

  void _logStartup(String phase) {
    debugPrint(
      '⏱️ JANNATI STARTUP | ' + phase + ' | ' +
      _startupClock.elapsedMilliseconds.toString() + 'ms',
    );
  }

  /// حاجب أول إقلاع (B3): المشهد لا يُكشف قبل اكتمال أصوله.
  bool _sceneReady = false;

  /// يُرفع بعد تلاشي الحاجب كي يُزال من الشجرة نهائيًا.
  bool _gateDismissed = false;
  int _assetsTotal = 0;
  int _assetsDone = 0;
  bool _platformInitStarted = false; // guard: prevent double initPlatformState
  String? _prototypeInitError;
  String? _productionInitError;
  bool _productionRenderFailed = false;
  bool _prototypeRenderFailed = false;
  bool _prototypeErrorExpanded = false;
  bool _prototypeDiagnosticsExpanded = false;
  final List<String> _prototypeDiagnostics = <String>[];
  // Keep transformed asset bounds separately so the 100-line runtime log cap cannot drop them.
  final Map<int, String> _natureFootprintDiagnostics = <int, String>{};
  int _natureLoadStarted = 0;
  int _natureLoadSucceeded = 0;
  int _natureLoadFailed = 0;
  // Keep at most two independent nature-pack loads/parses active. A single
  // serialized queue let one stalled AssetBundle read block every later islet.
  // Two lanes preserve a bound on parser pressure while avoiding head-of-line
  // blocking across all six placements.
  Future<void> _natureGlbQueuePrimary = Future<void>.value();
  Future<void> _natureGlbQueueSecondary = Future<void>.value();
  bool _nextNatureGlbUsesSecondary = false;
  // Parsed GLB templates are shared by path; each placed islet receives its own scene clone.
  final Map<String, Future<three.Object3D>> _naturePackTemplateCache = {};

  void _recordPrototypeDiagnostic(String message) {
    final line = '[${DateTime.now().toIso8601String()}] $message';
    _prototypeDiagnostics.add(line);
    // Preserve the complete in-session history; the old 100-line cap hid early asset events.
    debugPrint(line);
    if (mounted && !_disposed) setState(() {});
  }

  String _prototypeSceneMetrics() {
    var meshes = 0;
    var groups = 0;
    num vertices = 0;
    num triangles = 0;
    _scene.traverse((object) {
      if (object is three.Group) groups++;
      if (object is three.Mesh) {
        meshes++;
        final geometry = object.geometry;
        if (geometry != null) {
          final position = geometry.getAttribute('position');
          if (position != null) vertices += position.count.toInt();
          final index = geometry.index;
          triangles += index != null
              ? index.count.toInt() ~/ 3
              : (position?.count ?? 0).toInt() ~/ 3;
        }
      }
    });
    return 'Scene geometry | groups=$groups meshes=$meshes '
        'vertices=$vertices triangles=$triangles';
  }

  String _prototypeDiagnosticReport() {
    final productionCommit = _productionCommit.trim().isEmpty
        ? 'unavailable'
        : _productionCommit;
    const retiredAuditMarkers = <String>[
      'NATURE FOOTPRINT',
      'GROUND POINT |',
      'GROUND SPATIAL AUDIT',
      'NATURE ANCHOR',
      'NATURE MESH BASE',
      'GRASS B BASE',
      'GROUND COVERAGE',
      'GROUND BOUNDS',
    ];
    final operationalDiagnostics = _prototypeDiagnostics.where(
      (line) => !retiredAuditMarkers.any(line.contains),
    ).toList(growable: false);
    final previewMode = widget.prototypeMode;
    final error = previewMode ? _prototypeInitError : _productionInitError;
    return <String>[
      'JANNATI WEB DIAGNOSTICS',
      'Build: ${_productionBuildLabel()}',
      'Production commit: $productionCommit',
      'Scene mode: ${previewMode ? 'terrain-preview (isolated)' : 'production'}',
      'Build mode: ${kReleaseMode ? 'release' : kProfileMode ? 'profile' : 'debug'}',
      'Captured at: ${DateTime.now().toIso8601String()}',
      'Platform: ${kIsWeb ? 'web' : defaultTargetPlatform.name}',
      'Viewport: ${_width.toStringAsFixed(0)} x ${_height.toStringAsFixed(0)}',
      'GLB started: $_natureLoadStarted',
      'GLB loaded: $_natureLoadSucceeded',
      'GLB failed: $_natureLoadFailed',
      'Archipelago instances: ${_floatingIslets.length}/${ArchipelagoStyle.totalIslandCount}',
      'Archipelago detail meshes: $_floatingIsletDetailMeshes',
      'Production render failed: $_productionRenderFailed',
      '${previewMode ? 'Terrain preview init/render error:' : 'Production init/render error:'}',
      error ?? 'none',
      _loaded ? _prototypeSceneMetrics() : 'Scene geometry | not initialized',
      'Runtime diagnostic entries: ${operationalDiagnostics.length}',
      '',
      ...operationalDiagnostics,
    ].join('\\n');
  }

  // الدوران التلقائي كان يلفّ المشهد حول نقطة واحدة رغم المستخدم؛ صار مطفأً
  // افتراضيًا ويبقى زرّه في الشريط العلوي لمن يريده.
  bool _autoRotate = false;
  bool _soundEnabled = true;
  RewardType? _selectedFilter;

  /// كادر الافتتاح: منظور ثلاثي الأرباع من الجنوب الشرقي يجعل الجزيرة تُقرأ
  /// جزيرةً لا بقعة عشب — الحافة البعيدة والفراغ فوقها داخل الكادر.
  ///
  /// القياس محسوب لا مُقدَّر. الجزيرة الآن **٢٠٧ × ١٧٦** وحدة (نصف أبعاد
  /// ١٠٣٫٥ / ٨٧٫٩)، لا ٢٨٠×١٨٠ المستوية:
  ///   • (58,50,62) مسافة ٨٥  → الكاميرا **داخل** حلقة الجبال (نصف قطرها
  ///     ~٧٠–٨٠)، فسدّت الجدران الأرضية الأفق. هذه لقطة ما قبل الإصلاح.
  ///   • (170,130,200) مسافة ٢٩٤ وزاوية **٢٦°** → الجزيرة كاملة، لكن السطح
  ///     يُرى جانبيًا فتنضغط الممرات والبحيرتان في شريط رقيق.
  ///   • الكادر الأوسع الحالي (168,193,202) مسافة **٣٢٦** تقريبًا وبزاوية **٣٦°**:
  ///     (سمت ٣٩٫٨° عن +z). الكادر الحالي أوسع بنحو ١٣٪ ليُظهر طوق الجزيرة
  ///     كاملًا مع فراغ أكبر حولها، بدل ضغط المشهد على حدود الشاشة.
  /// `_resetCamera` يقرأ هذه القيم نفسها، فأي تعديل يسري على الزر أيضًا.
  static const double _kHomeX = 180;
  static const double _kHomeY = 206;
  static const double _kHomeZ = 216;
  static const double _kHomeTargetX = 0;
  static const double _kHomeTargetY = 2;
  static const double _kHomeTargetZ = 0;

  /// حدود نقطة النظر — تمنع الضياع في الضباب أو الصعود إلى السحب بالسحب
  /// الطولي، مع إبقاء كامل الجنة (x ±103.5، z ±87.9) في المتناول. كانت
  /// ±٧٨ / ±٥٦ تقطع ٢٥٪ من عرض الجزيرة و٣٦٪ من عمقها فلا تصل إلى الحافة أبدًا.
  static const double _kPanMinX = -110;
  static const double _kPanMaxX = 110;
  static const double _kPanMinZ = -95;
  static const double _kPanMaxZ = 95;
  static const double _kPanMinY = 0;
  static const double _kPanMaxY = 14;

  // تحليق الكاميرا إلى الغرسة الجديدة: يُشغَّل من زر الغرس فقط، وعندما تقع
  // الغرسة خارج الكادر الآمن. نُزيح الهدف والكاميرا بنفس المقدار فتبقى
  // المسافة والاتجاه كما هما، ويتغيّر موقع النظر وحده.
  static const int _kFlyMs = 900;
  three.Vector3? _flyTarget;
  three.Vector3? _flyOriginTarget;
  three.Vector3? _flyCameraFrom;
  int _flyStartMs = 0;
  bool get _isFlying => _flyTarget != null;

  // 🎬 جولة الفردوس السينمائية: تحليق انسيابي بطيء بين معالم الجنة
  bool _isCinematicTour = false;
  int _currentWaypointIndex = 0;
  int _tourSegmentStartMs = 0;
  // ValueNotifier لتحديث label الجولة بدون setState كامل (يتجنب إعادة بناء كل الشجرة)
  final ValueNotifier<String> _tourLabelNotifier =
      ValueNotifier('أفق الفردوس العام 🌴✨');
  static const int _kCinematicSegmentMs = 5800; // 5.8 ثوانٍ لكل محطة

  static final List<_CinematicWaypoint> _tourWaypoints = [
    _CinematicWaypoint(
      cameraPos: three.Vector3(_kHomeX, _kHomeY, _kHomeZ),
      lookTarget: three.Vector3(_kHomeTargetX, _kHomeTargetY, _kHomeTargetZ),
      label: 'أفق الفردوس العام 🌴✨',
    ),
    _CinematicWaypoint(
      cameraPos: three.Vector3(12.0, 26.0, -52.0),
      lookTarget: three.Vector3(-1.55, 6.0, -36.10),
      label: 'الشلال السماوي والمنبع المبارك 🌊',
    ),
    _CinematicWaypoint(
      cameraPos: three.Vector3(-28.0, 13.0, -18.0),
      lookTarget: three.Vector3(4.0, 3.0, -6.0),
      label: 'نهر الفردوس والرياض الجارية 🌿',
    ),
    _CinematicWaypoint(
      cameraPos: three.Vector3(-16.0, 7.5, 14.0),
      lookTarget: three.Vector3(0.0, 2.5, 0.0),
      label: 'الجسر الخشبي والفوانيس النورانية 🌉',
    ),
    _CinematicWaypoint(
      cameraPos: three.Vector3(-45.0, 11.5, 36.0),
      lookTarget: three.Vector3(-12.0, 4.0, 16.0),
      label: 'بساتين الغراس والنخيل اليانعة 🌴',
    ),
    _CinematicWaypoint(
      cameraPos: three.Vector3(50.0, 22.0, 42.0),
      lookTarget: three.Vector3(24.0, 3.5, 22.0),
      label: 'صرح القصر وهضبة النعيم 🏰',
    ),
    _CinematicWaypoint(
      cameraPos: three.Vector3(_kHomeX, _kHomeY, _kHomeZ),
      lookTarget: three.Vector3(_kHomeTargetX, _kHomeTargetY, _kHomeTargetZ),
      label: 'جنة الخلد وأفق الجزيرة 🌴✨',
    ),
  ];

  // ignore: unused_field
  late three.WebGLRenderTarget _renderTarget;
  dynamic _sourceTexture;
  final GlobalKey<three_jsm.DomLikeListenableState> _globalKey =
      GlobalKey<three_jsm.DomLikeListenableState>();
  late three_jsm.OrbitControls _controls;

  /// ساعة التمايل المشتركة: كائن واحد تقرأه كل مواد النخيل والشجر، فيكفي
  /// تحديثه مرة في [render] بدل تسعين تحديثًا. القيمة **ثوانٍ منذ بدء المشهد**
  /// لا طابعًا زمنيًا حقبيًا: float32 عند ١٫٧ مليار ثانية يتقدّم ~٢٥٦ ثانية
  /// فيتجمّد التمايل تمامًا.
  final Map<String, dynamic> _swayClock = newSwayClock();
  final int _swayClockOriginMs = DateTime.now().millisecondsSinceEpoch;

  final List<_AnimatedModel> _animatedModels = [];
  final List<three.Group> _floatingIslets = [];
  final List<double> _floatingIsletSpeeds = [];
  // Rounded low-poly geology replaces the old cone-shaped keel.
  late final three.SphereGeometry _floatingRoundedGeometry =
      three.SphereGeometry(1.0, 10, 7);
  late final three.DodecahedronGeometry _floatingShardGeometry =
      three.DodecahedronGeometry(1.6);
  int _floatingIsletDetailMeshes = 0;
  late final three.MeshPhongMaterial _floatingKeelMaterial =
      three.MeshPhongMaterial({
    "color": 0x65564A,
    "emissive": 0x17110D,
    "specular": 0x302820,
    "shininess": 4,
    "flatShading": true,
  });
  late final three.MeshPhongMaterial _floatingShardMaterial =
      three.MeshPhongMaterial({
    "color": 0x82715C,
    "emissive": 0x19140F,
    "shininess": 3,
    "flatShading": true,
  });
  late final three.MeshPhongMaterial _floatingSoftCrownMaterial =
      three.MeshPhongMaterial({
    "color": 0x6A9634,
    "emissive": 0x101B08,
    "shininess": 5,
    "flatShading": true,
  });
  late final three.MeshPhongMaterial _floatingGroveTrunkMaterial =
      three.MeshPhongMaterial({
    "color": 0x76543B,
    "emissive": 0x100A06,
    "shininess": 2,
    "flatShading": true,
  });
  late final three.MeshPhongMaterial _floatingGroveLeafMaterial =
      three.MeshPhongMaterial({
    "color": 0x4F8738,
    "emissive": 0x0A1607,
    "shininess": 6,
    "flatShading": true,
  });
  final List<_SavedEntry> _savedEntries = [];
  final List<_GoldBurst> _goldBursts = [];

  /// عدد مكافآت كل نوع من `rewards_list` — المصدر الوحيد لمرحلة الموديل.
  final Map<RewardType, int> _earnedByType = {};

  /// الزينة التي أُضيفت في هذه الجلسة، للتراجع بالضغط العادي.
  final List<_AnimatedModel> _sessionDecor = [];

  /// عمر الزينة: ٢٤ ساعة، لا تتجدد إلا بضغط المستخدم بعد انتهائها.
  static const Duration _kDecorLifetime = Duration(hours: 24);
  Timer? _decorTicker;

  /// لمسة المشهد تُقرأ من أحداث [DomLikeListenable] لا من GestureDetector:
  /// على الويب يرسم المشهد داخل HtmlElementView، فلا تدخل اللمسات في نظام
  /// إيماءات Flutter أصلًا. الأحداث التي تُحرّك الكاميرا هي نفسها التي تصل
  /// إلينا هنا، فنتفرّق بين اللمسة والسحبة بالمسافة والزمن.
  bool _scenePointerBound = false;
  Offset? _sceneTapDown;
  int _sceneTapDownMs = 0;

  /// مواضع الأصابع النشطة على المشهد. `DomLikeListenable` يرسل كل إصبع كحدث
  /// مستقل، فنحتفظ بها هنا لنعرف متى صار الإصبعان معًا ونقيس حركتهما.
  final Map<int, Offset> _scenePointers = <int, Offset>{};
  Offset? _twoFingerMid;
  double? _twoFingerPrevDist;
  bool _twoFingerTouched = false;

  /// الموديل المفحوص حاليًا (لمسة على شجرة تفتح بطاقته الزجاجية).
  RewardType? _inspectedType;
  int _inspectedTier = 1;
  int _inspectedStage = 0;
  bool _inspectedIsDecor = false;
  int? _inspectedExpiresAt;
  final Map<String, three.Object3D> _glbCache = {};
  // Staged models are swapped in one at a time. The GLTF loader shares the GL
  // context with the render loop, so a burst of concurrent parses stalls the
  // first frames of the scene.
  Future<void> _glbQueue = Future<void>.value();

  // Environment & Atmosphere Elements
  final List<three.Group> _clouds = [];
  final three.Group _particlesGroup = three.Group();
  final List<double> _particleInitialY = [];
  final List<double> _particleSpeeds = [];
  final three.Group _birdsGroup = three.Group();
  final three.Group _fallingLeavesGroup = three.Group();
  final List<three.Vector3> _leafVelocities = [];
  int _frameCount = 0;

  // 🌅 إضاءة اليوم (تلقائي حسب ساعة الجهاز / فجر / ظهيرة / ليل)
  DayLightMode _lightMode = DayLightMode.auto;
  double _starBaseOpacity = 0.0;
  three.Fog? _fog;
  three.Color? _bgColor;

  // 🎞️ انسياب التبديل اليدوي: من اللوحة المعروضة الآن إلى اللوحة الهدف.
  final Stopwatch _clock = Stopwatch();
  PhaseSpec? _appliedSpec;
  PhaseSpec? _tweenFrom;
  PhaseSpec? _tweenTo;
  double _tweenStartMs = 0.0;
  final double _tweenMs = kManualTransitionSeconds * 1000.0;

  // اسم الفترة على الزر: يُحدَّث عند تغيّرها فقط.
  Timer? _periodTicker;
  int _lastPeriodIndex = -1;

  three.Mesh? _skyMesh;
  three.MeshBasicMaterial? _skyMat;
  three.Group? _sunGroup;
  three.MeshBasicMaterial? _sunCoreMat;
  three.MeshBasicMaterial? _sunCoronaMat;
  three.MeshPhongMaterial? _cloudMat;
  three.AmbientLight? _ambientLight;
  three.DirectionalLight? _sunLight;
  three.DirectionalLight? _fillLight;

  /// ضوءا ارتداد من السحاب إلى قاعدة الجزيرة. نصف الجرف يواجه عكس الشمس في
  /// أي زاوية كاميرا تقريبًا، فبالإضاءة المحيطة وحدها يخرج أسودَ مصمتًا. ضوء
  /// واحد يترك الجهة المقابلة سوداء، فاثنان من جهتين متقابلتين يغطيان المحيط.
  three.DirectionalLight? _underLight;
  three.DirectionalLight? _underLightB;
  three.Points? _starPoints;
  three.PointsMaterial? _starMat;
  three.Points? _starHalo;
  three.PointsMaterial? _starHaloMat;

  // 🌿 مواد الأرض. تُبنى المواد فورًا بلون مصمت (تحل محلّها الخامة عند
  // وصولها) كي لا يتأخر أول إطار على فكّ ترميز الصور.  مرج الجزيرة وبلاطاته
  // تأتي بخاماتها داخل ملفات الـGLB، فلم يبقَ هنا إلا ما تبنيه الشيفرة.
  three.MeshPhongMaterial? _moundMat;
  three.MeshPhongMaterial? _proceduralMeadowMaterial;
  three.MeshPhongMaterial? _pathShoulderMaterial;
  three.DataTexture? _meadowTerrainTexture;
  // شبكة الأمان: الأسطوانة والقرص يبقيان ظاهرين حتى يصل موديل الهضبة،
  // فيُخفيان معًا. لو فشل التحميل تبقى الهضبة كما كانت بدل أن تختفي.
  three.Mesh? _plateauBluffMesh;
  three.Mesh? _plateauTopMesh;
  // جرف الجزيرة الطافية: تُحمَّل خامته مع خامات الأرض في نفس الدفعة.
  three.MeshPhongMaterial? _cliffMat;
  bool _groundTexturesRequested = false;
  final List<({three.Mesh mesh, MainIslandGroundKind kind})> _groundSurfaceMeshes =
      <({three.Mesh mesh, MainIslandGroundKind kind})>[];
  MainIslandGroundSurface? _groundSurface;
  late final MainIslandTerrainProfile _mainIslandTerrainProfile =
      MainIslandTerrainProfile(outline: kNatureWorldOutline);
  late final JannatiHydrologyField _mainIslandHydrologyField =
      JannatiHydrologyField();
  late final JannatiTerrainCore _mainIslandTerrainCore = JannatiTerrainCore(
    boundary: kNatureWorldOutline,
    baseHeight: -0.04,
    // Phase 2: stronger island-scale landforms, restrained mid/fine noise,
    // and a broader sculpted coastal shelf without periodic sine waves.
    broadRelief: 1.42,
    mediumRelief: 0.36,
    fineRelief: 0.04,
    coastDrop: 0.68,
    coastWidth: 10.5,
    // Texture and smooth normals carry fine detail; eight-unit spacing
    // makes the surface practical to rebuild after a sculpt gesture.
    maxEdgeLength: 8.0,
    lookupCellSize: 8.0,
    heightModifier: _mainIslandHydrologyField.deformHeightAt,
  );
  late final JannatiTerrainWorld _mainIslandTerrainWorld =
      JannatiTerrainWorld(_mainIslandTerrainCore);
  bool _terrainWorldRestored = false;
  bool _terrainEditMode = false;
  bool _terrainWaterMode = false;
  bool _terrainPointerActive = false;
  bool _terrainEditorBusy = false;
  bool _terrainControlsWereEnabled = true;
  JannatiTerrainEditMode _terrainBrushMode = JannatiTerrainEditMode.raise;
  double _terrainBrushRadius = 11.0;
  double _terrainBrushStrength = 0.62;
  double _terrainFlattenTarget = 0.0;
  final List<List<double>> _terrainStrokePoints = <List<double>>[];
  three.Mesh? _terrainMeadowMesh;
  three.Mesh? _terrainShellMesh;
  three.Group? _terrainParent;
  three.Material? _terrainWaterMaterial;
  final List<three.Mesh> _terrainWaterMeshes = <three.Mesh>[];
  // Parsed GLBs are retained across preview-style changes. The cached source
  // scenes stay immutable; each style gets cloned materials and shared geometry.
  final Map<String, Future<dynamic>> _groundGltfCache = <String, Future<dynamic>>{};
  String _groundCoverageStatus = 'GROUND pending';
  final List<String> _groundSpatialDiagnostics = <String>[];
  final Map<int, String> _natureAnchorDiagnostics = <int, String>{};
  // Lowest transformed vertex bands, retained until the ground sampler is ready.
  final Map<int, List<List<double>>> _natureBaseAnchors =
      <int, List<List<double>>>{};
  final Map<int, String> _natureBaseDiagnostics = <int, String>{};
  final List<String> _grassBBaseDiagnostics = <String>[];
  MainIslandGroundSurface? _natureMountainSurface;
  MainIslandGroundSurface? _natureLakeShoreSurface;
  MainIslandGroundSurface? _natureLakeWaterSurface;
  final List<three.Mesh> _natureLakeWaterMeshes = <three.Mesh>[];
  three.Material? _natureLakeWaterMaterial;
  final List<({three.Object3D object, double offset})> _groundCoverObjects =
      <({three.Object3D object, double offset})>[];
  // Own only geometries cloned/generated for a replaceable ground group.
  // Cached GLB template geometry remains shared and must never be disposed here.
  final Map<three.Group, Set<three.BufferGeometry>> _groundOwnedGeometries =
      <three.Group, Set<three.BufferGeometry>>{};

  /// النهر السماوي: شبكات الماء والجدار والشلالين. يُبنى مرة عند الإقلاع،
  /// ويُحرَّك في كل إطار بـ[render].
  CelestialRiver? _celestialRiver;

  final Random _rng = Random(42);

  static const double _kGroundW = 280.0;
  static const double _kGroundD = 180.0;
  static const double _kMinSpacing = 8.5;

  // ---- حدود الزرع على جزيرة الطبيعة ----
  /// نطاق الزراعة داخل الجزيرة. القبول النهائي يتطلب أيضًا وجود مثلث أرض فعلي،
  /// لذلك لا يسمح المستطيل وحده بالغرس في الفراغات أو خارج المحيط.
  /// المرج المبلَّط يمتد x ≈ −٧٨..٨٥ و z ≈ −٥٢..٨٣،
  /// فالمستطيل يقصّ الحواف المتعرّجة ويترك هامشًا قبل الفراغ. المساحة الصالحة
  /// ٧٦٢٩ م² ≈ **٩٢ موضعًا** بتباعد ٨٫٥، مقابل ٥٢ على الأرض القديمة
  /// (٤٣٥٦ م²) — التوسيع ضروري كي لا يمتلئ المرج قبل منتصف سلّم النمو.
  static const double _kPlantMinX = -76.0;
  static const double _kPlantMaxX = 82.0;
  static const double _kPlantMinZ = -48.0;
  static const double _kPlantMaxZ = 76.0;

  /// هامش الإبعاد عن شاطئ البحيرة وعن سفح الجبل: داخله يغرق الموديل في الماء
  /// أو في الصخر.
  static const double _kPlantClearance = 1.0;

  // الهضبة (القصور والمساجد). على أرض الجزيرة الجديدة لا متسع لهضبة
  // ٤٢٫٩ × ٣٠٫٤: أكبر جيب خالٍ من الجبال والبحيرات نصف قطره ~١٥. صُغّرت إلى
  // **٣٠ × ٢١٫٢** — نسبة الموديل الطبيعية (١٫٨٨ : ١٫٣٣) — في (٢٤، ٢٢)،
  // والخلوص المقيس عن أقرب سفح جبل ٥٫٨ وحدة. المقياس يبقى **موحّدًا على
  // المحاور الثلاثة** فلا تمطيط يشدّ التكستشر.
  // الارتفاع ٢٫٨٥ = ٤٫٠٨ × (٣٠ ÷ ٤٢٫٩)، وسطح المشي هو سطح الأرض لا رؤوس
  // الخصلات (سطح الموديل ٢٫٩٧ عند هذا العرض).
  static const double _kPlateauX = 24.0;
  static const double _kPlateauZ = 22.0;
  static const double _kPlateauRadiusX = 15.0;
  static const double _kPlateauRadiusZ = 10.6;
  static const double _kPlateauHeight = 2.85;

  /// نصف قطر فناء الرصف البيضاوي على سطح الهضبة (٤٨٪ / ٤٤٪ من نصف قطرها).
  /// يُقرأ من مكانين: `_buildPlateauPaving` ترصف داخله، و`_buildGrassTufts`
  /// تُفرّغه من العشب — الخصلات كانت تخترق البلاط كأشواك خضراء. ثابت واحد
  /// يمنع انحراف الاثنين عن بعضهما.
  static const double _kPavingRadiusX = 7.2;
  static const double _kPavingRadiusZ = 4.7;

  /// سقف عدد الموديلات في المشهد. كان ٦٥ فامتلأ الزرع اليدوي المشهد وتوقّف
  /// قبل أن يرى اللاعب مرحلة النماء الثانية، ثم ١٢٠ على الأرض القديمة. جزيرة
  /// الطبيعة تستوعب ~٩٢ موضعًا (٧٦٢٩ م² بتباعد ٨٫٥)، فـ٩٢ هو أقصى ما يُملأ
  /// بلا تكدّس حقيقي؛ وما زاد عنه يُحفظ في `rewards_3d` ويظهر بعد الترقية أو
  /// التقليم.
  static const int _kMaxSceneModels = 92;

  @override
  void initState() {
    super.initState();
    // The prototype is a read-only sandbox: do not load, expire, or persist
    // any of the user's production garden data.
    if (widget.prototypeMode) return;
    final int savedMode = _storage.getDayLightMode();
    _lightMode = (savedMode >= 0 && savedMode < DayLightMode.values.length)
        ? DayLightMode.values[savedMode]
        : DayLightMode.auto;
    _clock.start();
    _lastPeriodIndex = periodIndexAtHour(_currentHour());

    // اسم الفترة على الزر يبقى محدّثًا (إعادة بناء عند تغيّرها فقط).
    _periodTicker = Timer.periodic(const Duration(minutes: 1), (_) {
      if (!mounted) return;
      final int p = periodIndexAtHour(_currentHour());
      if (p != _lastPeriodIndex) {
        _lastPeriodIndex = p;
        setState(() {});
      }
    });

    // الزينة تنتهي بعد ٢٤ ساعة، ولا تُعاد تلقائيًا. الفحص الدوري يزيل
    // المنتهي أثناء التشغيل ويكتب الحالة مرة واحدة فقط عند وجود تغيير.
    _decorTicker = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _sweepExpiredDecor(),
    );

    _loadSaved();
  }

  /// الوقت الحالي ككسر ساعة (14.5 = الثانية والنصف بعد الظهر).
  double _currentHour() {
    final DateTime now = DateTime.now();
    return now.hour + now.minute / 60.0 + now.second / 3600.0;
  }

  /// اللوحة التي يجب أن يكون عليها المشهد الآن.
  PhaseSpec _targetSpec() => specForMode(_lightMode, _currentHour());

  // =========================================================================
  // 🌿 ارتفاع الأرض — مصدر الحقيقة الوحيد
  // =========================================================================

  /// مركز البحيرة الوسطى (التي يعبرها الجسر).
  ///
  /// تُقرأ من `kNatureLakes` المُولَّدة لا من أرقام مكتوبة هنا: المركز ونصف
  /// القطر يأتيان من نفس مصفوفة الموديل في المشهد الأصلي.
  List<double> get _centralLake => kNatureLakes[1];

  /// هل تقع النقطة داخل دائرة بحيرة؟ [margin] يوسّع نصف القطر.
  ///
  /// [shore] = true يستخدم **حدّ الشاطئ** (المرتفع بنحو ١٫٢ فوق المرج) بدل
  /// حدّ الماء، وهو ما تقرأه قواعد الزرع: الموديل على الشاطئ يغرق في الحجر.
  bool _isInLake(double x, double z, {double margin = 0.0, bool shore = true}) {
    for (final lake in kNatureLakes) {
      final dx = x - lake[0];
      final dz = z - lake[1];
      final r = (shore ? lake[3] : lake[2]) + margin;
      if (dx * dx + dz * dz < r * r) return true;
    }
    return false;
  }

  /// هل تقع النقطة على سفح جبل؟ الأثر مُقاس من هندسة الموديل نفسه.
  bool _isOnMountain(double x, double z, {double margin = 0.0}) {
    for (final mountain in kNatureMountains) {
      final dx = x - mountain[0];
      final dz = z - mountain[1];
      final r = mountain[2] + margin;
      if (dx * dx + dz * dz < r * r) return true;
    }
    return false;
  }

  /// هل تصلح ([x]، [z]) ليقف عليها موديل؟ داخل مستطيل الزرع، على المرج لا
  /// في بحيرة ولا على سفح جبل.
  bool _isPlantable(double x, double z) {
    if (!MainIslandGroundSurface.containsPoint(kNatureOutline, x, z)) {
      return false;
    }
    if (x < _kPlantMinX || x > _kPlantMaxX) return false;
    if (z < _kPlantMinZ || z > _kPlantMaxZ) return false;
    final surface = _groundSurface;
    if (surface != null && surface.sampleAt(x, z) == null) return false;
    if (_isInLake(x, z, margin: _kPlantClearance)) return false;
    if (_isOnMountain(x, z, margin: _kPlantClearance)) return false;
    // مجرى النهر السماوي: الماء والجدار يحتاجان ٣٫٤٥ حول خط المنتصف.
    return kCelestialRiverRoute.distanceTo(x, z) >=
        kCelestialRiverPlantClearance;
  }

  /// One sampling contract for placement: plateau or the exact rendered
  /// meadow/path face. The flat plateau is an explicit surface, not a Y=0
  /// fallback for missing meadow triangles.
  MainIslandGroundSample? _sampleMainIslandGround(double x, double z) {
    final dx = (x - _kPlateauX) / _kPlateauRadiusX;
    final dz = (z - _kPlateauZ) / _kPlateauRadiusZ;
    if (dx * dx + dz * dz < 1.0) {
      return const MainIslandGroundSample(
        height: _kPlateauHeight,
        normalX: 0,
        normalY: 1,
        normalZ: 0,
        kind: MainIslandGroundKind.meadow,
      );
    }
    if (_mainIslandTerrainWorld.edits.undoCount > 0) {
      final sample = _mainIslandTerrainWorld.sampleAt(x, z);
      if (sample != null) return MainIslandGroundSample(height: sample.height, normalX: sample.normalX, normalY: sample.normalY, normalZ: sample.normalZ, kind: MainIslandGroundKind.meadow);
    }
    return _groundSurface?.sampleAt(x, z);
  }

  /// Legacy scalar facade. A missing sample is explicit; callers that require
  /// a valid planting position must pass _isPlantable before reaching here.
  double _calculateGroundElevation(double x, double z) =>
      _sampleMainIslandGround(x, z)?.height ?? 0.0;

  void _alignObjectToGroundNormal(
    three.Object3D object,
    MainIslandGroundSample sample,
  ) {
    object.rotation.x = atan2(sample.normalZ, sample.normalY);
    object.rotation.z = -atan2(sample.normalX, sample.normalY);
  }

  /// أقرب بقعة صالحة للزرع من ([x]، [z]) — تُستخدم عند تحميل مواضع قديمة
  /// صارت داخل بحيرة أو جبل بعد تبديل الأرض.
  List<double> _relocateToPlantable(double x, double z) {
    if (_isPlantable(x, z)) return <double>[x, z];
    for (var r = 2.0; r <= 120.0; r += 2.0) {
      for (var i = 0; i < 24; i++) {
        final a = i / 24 * pi * 2;
        final nx = x + r * cos(a);
        final nz = z + r * sin(a);
        if (_isPlantable(nx, nz)) return <double>[nx, nz];
      }
    }
    // وسط المرج الشمالي مفتوح دائمًا: احتياط أخير بلا بحث.
    return <double>[0.0, 24.0];
  }

  void _loadSaved() {
    final raw = _storage.getRewards3D();
    final now = DateTime.now().millisecondsSinceEpoch;
    _savedEntries.clear();
    bool needsSave = false;
    for (final r in raw) {
      final entry = _SavedEntry.fromJson(r);

      // الزينة المنتهية لا تعود بعد إعادة الفتح: الدورة لا تتجدد تلقائيًا.
      if (entry.isDecor && entry.expiresAt != null && entry.expiresAt! <= now) {
        needsSave = true;
        continue;
      }

      double sx = entry.x;
      double sz = entry.z;

      // 1. أي موضع صار في بحيرة أو على سفح جبل أو خارج مستطيل الزرع بعد
      // تبديل الأرض يُنقل إلى أقرب بقعة صالحة، والحفظ يحدث مرة واحدة.
      if (!_isPlantable(sx, sz)) {
        final spot = _relocateToPlantable(sx, sz);
        sx = spot[0];
        sz = spot[1];
        needsSave = true;
      }

      // 3. Dynamic Hill Elevation Clamping
      final double sy = _calculateGroundElevation(sx, sz);
      if ((sy - entry.y).abs() > 0.1) {
        needsSave = true;
      }

      _savedEntries.add(
        _SavedEntry(
          entry.type,
          sx,
          sy,
          sz,
          tier: entry.tier,
          stage: entry.stage,
          isDecor: entry.isDecor,
          expiresAt: entry.expiresAt,
        ),
      );
    }
    if (needsSave) {
      _writeSaved();
      debugPrint('🧹 Cleaned up 3D rewards (expired decor / hills)');
    }
    debugPrint('📂 Loaded ${_savedEntries.length} 3D entries from storage');
  }

  /// يطبّق سلّم التطور على المشهد: ١–٩ نسخ من الفسلة، وعند ١٠ تندمج في
  /// نموذج واحد أكبر قليلًا، ثم يبقى لكل نوع نموذج واحد تتغيّر مرحلته.
  ///
  /// الزينة لا تدخل في الحساب: هي نماذج إضافية لها مسارها المؤقت.
  void _applyEvolution({bool notify = true}) {
    final rewards = _storage.getAllRewards();
    final byType = <RewardType, int>{};
    for (final r in rewards) {
      byType[r.type] = (byType[r.type] ?? 0) + 1;
    }

    var changed = false;

    for (final type in RewardType.values) {
      final earned = byType[type] ?? 0;
      final previous = _earnedByType[type] ?? 0;
      _earnedByType[type] = earned;

      final tier = modelTierForCount(earned);
      final stage = modelStageForCount(earned);
      final multiplier = modelScaleMultiplier(earned);
      final tint = modelTintForCount(earned);
      final target = modelDisplayCount(earned);

      // النماذج المكتملة أولًا، ثم الشتلات المنتظرة للدمج. الترتيب ضروري لأن
      // الشتلات تُضاف في آخر القائمة، والفرز بالمرحلة يضمن أن الفهرس الأول
      // يخص النموذج المكتمل حتى لو عاد ترتيب الحفظ مختلفًا.
      final existing =
          _animatedModels.where((m) => m.type == type && !m.isDecor).toList()
            ..sort((a, b) => b.stage.compareTo(a.stage));

      // 1. حدّث النماذج القائمة في مكانها.
      final fixed = existing.length < target ? existing.length : target;
      for (var i = 0; i < fixed; i++) {
        final m = existing[i];
        final isFull = modelIsFull(earned, i);
        // الشتلة الفردية تبقى كما هي: بلا تكبير ولا تلوين، مهما كانت المرحلة.
        final mTier = isFull ? tier : 1;
        final mStage = isFull ? stage : 0;
        final mMultiplier = isFull ? multiplier : 1.0;
        final mTint = isFull ? tint : null;
        final styleChanged =
            m.tier != mTier ||
            m.stage != mStage ||
            (m.scaleMultiplier - mMultiplier).abs() > 0.0001 ||
            m.tint != mTint;
        m.tier = mTier;
        m.stage = mStage;
        m.scaleMultiplier = mMultiplier;
        m.tint = mTint;
        if (styleChanged) {
          _restyleModel(m);
          changed = true;
        }
        if (m.entry != null) {
          m.entry!.tier = mTier;
          m.entry!.stage = mStage;
        }
      }

      // 2. احذف الزائد: الشتلات التسع تندمج في النموذج الجديد عند العتبة.
      for (var i = existing.length - 1; i >= target; i--) {
        _removeModel(existing[i]);
        changed = true;
      }

      // 3. أضف الناقص، لكل موضع حجمه: مكتمل أو شتلة فردية.
      for (var i = existing.length; i < target; i++) {
        final isFull = modelIsFull(earned, i);
        final pos = addModelAt(
          type: type,
          tier: isFull ? tier : 1,
          stage: isFull ? stage : 0,
          scaleMultiplier: isFull ? multiplier : 1.0,
          tint: isFull ? tint : null,
          persist: false,
          ignoreCap: true,
        );
        if (pos == null) break;
        changed = true;
      }

      // وميض ذهبي عند ارتقاء النوع — لا في أول تحميل.
      if (previous > 0 &&
          earned > previous &&
          modelTierForCount(earned) > modelTierForCount(previous)) {
        _AnimatedModel? anchor;
        for (final m in _animatedModels) {
          if (m.type == type && !m.isDecor) anchor = m;
        }
        if (anchor != null) _spawnGoldBurst(anchor.mesh.position);
      }
    }

    if (changed) {
      _writeSaved();
      debugPrint('🌱 Evolution applied · ${rewards.length} rewards');
    }
    if (notify && mounted) setState(() {});
  }

  /// يحذف موديلًا من المشهد ومن سجل الحفظ معًا.
  void _removeModel(_AnimatedModel model) {
    _scene.remove(model.mesh);
    _animatedModels.remove(model);
    _sessionDecor.remove(model);
    if (model.entry != null) _savedEntries.remove(model.entry);
  }

  void _writeSaved() {
    _storage.saveRewards3D(_savedEntries.map((e) => e.toJson()).toList());
  }

  /// الزينة الحقيقية المسجّلة لنوع ما (لها `expiresAt`). ترجع null إذا لم تُغرس
  /// بعد. الزينة الترحيبية (`expiresAt: null`) لا تُحسب زينة نشطة.
  _AnimatedModel? _activeDecorOf(RewardType type) {
    for (final m in _animatedModels) {
      if (m.isDecor && m.type == type && m.expiresAt != null) return m;
    }
    return null;
  }

  bool _decorActiveFor(RewardType type) => _activeDecorOf(type) != null;

  /// اكتملت الدورة حين تكون الأنواع الستة كلها مزروعة. غرس نوع واحد لا يمنع
  /// غرس الأنواع الأخرى، لكن النوع الواحد لا يُكرَّر قبل انتهاء ٢٤ ساعته.
  bool get _decorCycleActive => RewardType.values.every(_decorActiveFor);

  /// أطول مدة متبقية في الزينة الحالية (للعرض على الزر).
  Duration get _decorRemaining {
    final now = DateTime.now().millisecondsSinceEpoch;
    var maxMs = 0;
    for (final m in _animatedModels) {
      final at = m.expiresAt;
      if (!m.isDecor || at == null) continue;
      final left = at - now;
      if (left > maxMs) maxMs = left;
    }
    return Duration(milliseconds: maxMs);
  }

  /// يزيل الزينة المنتهية أثناء التشغيل. لا يولّد بديلًا: التجديد قرار المستخدم.
  void _sweepExpiredDecor() {
    if (!_loaded || _disposed) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final expired = _animatedModels
        .where((m) => m.isDecor && m.expiresAt != null && m.expiresAt! <= now)
        .toList();
    for (final m in expired) {
      _removeModel(m);
    }
    if (expired.isNotEmpty) {
      _writeSaved();
      debugPrint('🍂 ${expired.length} decor models expired');
    }
    // تحديث العدّاد والعد التنازلي على الزر.
    if (mounted && (expired.isNotEmpty || _decorCycleActive)) setState(() {});
  }

  void initSize(BuildContext context) {
    if (_screenSize != null) return;
    final mqd = MediaQuery.of(context);
    _screenSize = mqd.size;
    initPlatformState();
  }

  Future<void> initPlatformState() async {
    if (_platformInitStarted) return; // guard: skip if already initializing
    _platformInitStarted = true;
    _logStartup('platform_init:start');
    _width = _screenSize!.width;
    _height = _screenSize!.height;

    _three3dRender = FlutterGlPlugin();

    Map<String, dynamic> options = {
      "antialias": true,
      "alpha": false,
      "width": _width.toInt(),
      "height": _height.toInt(),
      "dpr": _dpr,
    };

    try {
      final pluginInitWatch = Stopwatch()..start();
      await _three3dRender.initialize(options: options);
      _logStartup('flutter_gl_initialize:' +
          pluginInitWatch.elapsedMilliseconds.toString() + 'ms');
      if (!mounted || _disposed) return;
      setState(() {});

      // لا يكفي وجود State الخاص بـDomLikeListenable؛ يجب أن يكون عنصر
      // Canvas نفسه قد أُدرج فعليًا في DOM قبل طلب سياق WebGL.
      if (!await _waitForSceneHost()) {
        throw StateError('لم يتم إدراج Canvas الخاص بالمشهد في صفحة الويب');
      }
      if (!mounted || _disposed) return;

      if (kIsWeb) {
        final dynamic canvas = _three3dRender.element;
        canvas.style
          ..width = '${_width}px'
          ..height = '${_height}px'
          ..display = 'block';

        // طلب gl هنا يُنشئ WebGL2 فعليًا داخل flutter_gl؛ prepareContext
        // وحده لا ينشئ السياق على الويب.
        final dynamic gl = _three3dRender.gl;
        final dynamic version = gl.getParameter(0x1F02);
        if (version == null) {
          throw StateError('تعذر إنشاء WebGL2 context');
        }
        debugPrint('🟢 prototype WebGL context ready: $version');
        debugPrint(
          '🟢 prototype canvas connected=${canvas.isConnected}, '
          'size=${canvas.width}x${canvas.height}',
        );
      }

      final contextWatch = Stopwatch()..start();
      await _three3dRender.prepareContext();
      _logStartup('prepare_context:' +
          contextWatch.elapsedMilliseconds.toString() + 'ms');
      if (!mounted || _disposed) return;
      initScene();
    } catch (error, stackTrace) {
      debugPrint('🔴 ${widget.prototypeMode ? 'prototype' : 'production'} initialization failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) {
        setState(() {
          if (widget.prototypeMode) {
            _prototypeInitError = '$error\n$stackTrace';
          } else {
            _productionInitError = '$error\n$stackTrace';
          }
        });
      }
    }
  }

  /// لا يُنشأ المشهد قبل أن يكون [DomLikeListenable] في الشجرة.
  ///
  /// مُنشئ `OrbitControls` يقرأ `_globalKey.currentState` فورًا
  /// (`domElement` getter) ويرمي `Unexpected null value` إن لم يُبنَ العنصر
  /// بعد. في علامة تبويب خلفية يؤجّل Chrome إطارات Flutter، فيسبق مؤقّت
  /// الـ100ms أول إطار ويبقى المشهد أسود إلى الأبد. ننتظر العنصر بدل الانهيار.
  Future<bool> _waitForSceneHost() async {
    for (var i = 0; i < 100; i++) {
      if (_disposed) return false;
      if (_globalKey.currentState != null) {
        // endOfFrame يضمن اكتمال بناء HtmlElementView، وليس مجرد إنشاء
        // State الحاوية التي تسبقه في شجرة Flutter.
        await WidgetsBinding.instance.endOfFrame;
        if (_disposed) return false;
        if (!kIsWeb) return true;
        final dynamic canvas = _three3dRender.element;
        if (canvas.isConnected == true &&
            canvas.width > 0 &&
            canvas.height > 0) {
          return true;
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    debugPrint(
      '⚠️ scene canvas was not attached: '
      'host=${_globalKey.currentState != null}',
    );
    return false;
  }

  void _onResize(double newW, double newH) {
    if (newW <= 0 || newH <= 0) return;
    if ((_width - newW).abs() < 1 && (_height - newH).abs() < 1) return;
    _width = newW;
    _height = newH;
    if (_renderer != null && _camera is three.PerspectiveCamera) {
      final pCam = _camera as three.PerspectiveCamera;
      pCam.aspect = newW / newH;
      if (newW < newH) {
        pCam.fov = 56.0;
      } else {
        pCam.fov = 44.0;
      }
      pCam.updateProjectionMatrix();
      _renderer!.setSize(newW, newH, false);
      _controls.update();
    }
  }

  // =========================================================================
  // 🌅 1. RICH EMERALD ATMOSPHERE & GOLDEN SUN
  // =========================================================================

  void _buildAtmosphere() {
    // 1. Celestial Emerald Sky Dome
    //    fog: false — حتى تظهر سماء الليل الكحلية بوضوح (الضباب يخصّ الأرض فقط)
    // Keep the camera inside the sky dome even at the portrait fit distance.
    final skyGeo = three.SphereGeometry(700, 24, 16);
    _skyMat = three.MeshBasicMaterial({
      "color": 0x1A543E,
      "side": three.BackSide,
      "fog": false,
    });
    _skyMesh = three.Mesh(skyGeo, _skyMat!);
    _scene.add(_skyMesh!);

    // 2. Radiant Golden Sun (يتغيّر موضعه ولونه مع طور الإضاءة)
    _sunGroup = three.Group();
    _sunGroup!.position.set(50, 90, -90);

    _sunCoreMat = three.MeshBasicMaterial({"color": 0xFFFDF0});
    _sunGroup!.add(three.Mesh(three.SphereGeometry(16, 16, 16), _sunCoreMat!));

    _sunCoronaMat = three.MeshBasicMaterial({
      "color": 0xFFE082,
      "transparent": true,
      "opacity": 0.5,
    });
    _sunGroup!.add(
      three.Mesh(three.SphereGeometry(32, 16, 16), _sunCoronaMat!),
    );
    _scene.add(_sunGroup!);

    // قرص الشمس كرة نصف قطرها ١٦ على بعد ~٢٠٠ وحدة من كاميرا الافتتاح: قطره
    // ٩° أي خمسة أضعاف حجمه في أي مشهد مرجعي، وكان يملأ ربع الشاشة ويُقصّ
    // عند الحافة العليا. التصغير لا يغيّر لونه ولا موضعه من لوحة النهار، فهو
    // تصحيح حجم زاوي فقط.
    _sunGroup!.scale.set(0.5, 0.5, 0.5);

    // 3. Floating Stylized Clouds
    _clouds.clear();
    _cloudMat = three.MeshPhongMaterial({
      "color": 0xFFFAF0,
      "emissive": 0x1A3A28,
      "shininess": 30,
      "transparent": true,
      "opacity": 0.88,
      "flatShading": true,
    });

    // سحب القاعدة تُرى من فوق عند أقصى تصغير، والكرة المسطّحة المتعددة
    // الأوجه تُقرأ صخرةً بيضاء لا سحابة. مادة ناعمة شبه شفافة بلا كتابة
    // عمق تجعل تراكب الكرات ضبابًا متصلًا.
    final mistMat = three.MeshPhongMaterial({
      "color": 0xFFFAF0,
      "emissive": 0x2A4A38,
      "shininess": 6,
      "transparent": true,
      "opacity": 0.32,
      "depthWrite": false,
      "flatShading": false,
    });

    final cloudPositions = [
      three.Vector3(-240, 118, -120),
      three.Vector3(-70, 132, 210),
      three.Vector3(150, 124, -220),
      three.Vector3(250, 112, 90),
      three.Vector3(-20, 138, -70),
      // سحب القاعدة: تحجب النهاية المدبّبة للجرف من الزوايا المنخفضة (وأفق
      // الكاميرا يسمح بالنزول إلى ~٨٥°)، وتُكمل إحساس الطفو. ارتفاعها تحت
      // الصفر لأن الجزيرة نفسها بين ٠ و‎-٥٦.
      three.Vector3(-158, -22, 34),
      three.Vector3(24, -30, -156),
      three.Vector3(176, -26, -36),
      three.Vector3(-44, -36, 148),
      three.Vector3(104, -40, 18),
    ];

    for (final cPos in cloudPositions) {
      final cloud = three.Group();
      cloud.position.copy(cPos);
      final isMist = cPos.y < 0;
      if (isMist) cloud.scale.set(1.4, 1.3, 1.4);

      final puffSizes = [9.0, 14.0, 10.0, 8.0];
      final puffOffsets = [
        three.Vector3(-9, 0, 0),
        three.Vector3(0, 3, 0),
        three.Vector3(9, -1, 0),
        three.Vector3(0, -1, 5),
      ];

      for (int p = 0; p < puffSizes.length; p++) {
        // الضباب يُرى من فوق على مسافة قريبة، فكرة بـ٧×٦ قطعة تخرج سداسية
        // واضحة الزوايا. ١٦×١٢ تعطي حافة ناعمة، وعددها ٢٠ جسمًا فقط.
        final puffGeo = isMist
            ? three.SphereGeometry(puffSizes[p], 16, 12)
            : three.SphereGeometry(puffSizes[p], 7, 6);
        final puff = three.Mesh(puffGeo, isMist ? mistMat : _cloudMat!);
        puff.position.copy(puffOffsets[p]);
        puff.scale.set(1.4, 0.7, 1.0);
        cloud.add(puff);
      }

      _clouds.add(cloud);
      _scene.add(cloud);
    }

    // 4. Starfield (يظهر في طور الليل الزمردي فقط)
    _buildStarField();
  }

  /// ✨ حقل النجوم — طبقتان فقط (Points) لتفادي إثقال WebGL بمئات الأجسام.
  /// كل الأرقام تُقرأ من [starField] في `three/day_palette.dart`.
  void _buildStarField() {
    final int starCount = starField.count;
    final List<double> positions = [];
    for (int i = 0; i < starCount; i++) {
      final double theta = _rng.nextDouble() * pi * 2;
      // النجوم مكثّفة نحو الأفق لأن السماء المرئية شريط ضيّق أعلى المشهد
      final double phi = pi * (0.20 + _rng.nextDouble() * 0.30);
      final double r = 300.0 + _rng.nextDouble() * 60.0;
      positions.add(r * sin(phi) * cos(theta));
      positions.add(r * cos(phi) + 20.0);
      positions.add(r * sin(phi) * sin(theta));
    }

    // هندسة واحدة تُشارَك بين الطبقتين (بلا تكرار في الذاكرة)
    final starGeo = three.BufferGeometry();
    starGeo.setAttribute(
      'position',
      three.Float32BufferAttribute(Float32Array.from(positions), 3),
    );

    // الطبقة 1: نجوم حادّة — fog: false حتى لا تبتلعها ضبابية المشهد البعيدة
    _starMat = three.PointsMaterial({
      "color": 0xFFFFFF,
      "size": starField.size,
      "sizeAttenuation": true,
      "transparent": true,
      "opacity": 0.0,
      "fog": false,
      "depthWrite": false,
      "blending": three.AdditiveBlending,
    });
    _starPoints = three.Points(starGeo, _starMat!);
    _starPoints!.frustumCulled = false;
    _scene.add(_starPoints!);

    // الطبقة 2: هالة ناعمة حول كل نجمة (توهّج) بمزج إضافي
    _starHaloMat = three.PointsMaterial({
      "color": starField.haloColor,
      "size": starField.haloSize,
      "sizeAttenuation": true,
      "transparent": true,
      "opacity": 0.0,
      "fog": false,
      "depthWrite": false,
      "blending": three.AdditiveBlending,
    });
    _starHalo = three.Points(starGeo, _starHaloMat!);
    _starHalo!.frustumCulled = false;
    _scene.add(_starHalo!);
  }

  /// 🎨 يطبّق لوحة إضاءة على المشهد بتعديل القيم **في مكانها** (بلا تخصيص ذاكرة).
  /// الكلفة ~صفر: لا حذف/إضافة أضواء، ولا لمس لشجرة المشهد، ولا إعادة بناء شيدر.
  void _applySpec(PhaseSpec spec) {
    _appliedSpec = spec;

    // قبة السماء (بلا ضباب) + أبخرة الأفق
    _bgColor?.setHex(spec.skyColor);
    _fog?.color.setHex(spec.fogColor);
    _skyMat?.color.setHex(spec.skyColor);

    // الإضاءة
    _ambientLight?.color?.setHex(spec.ambient);
    _ambientLight?.intensity = spec.ambientIntensity;
    _sunLight?.color?.setHex(spec.sun);
    _sunLight?.intensity = spec.sunIntensity;
    _sunLight?.position.set(
      spec.lightPos[0],
      spec.lightPos[1],
      spec.lightPos[2],
    );
    _fillLight?.color?.setHex(spec.fill);
    _fillLight?.intensity = spec.fillIntensity;
    // ارتداد القاعدة يبقى ظاهرًا في الليل أيضًا، لكنه يخفت مع الإضاءة العامة.
    final double underIntensity = 0.45 + 0.55 * spec.ambientIntensity;
    _underLight?.intensity = underIntensity;
    _underLightB?.intensity = underIntensity;

    // الشمس/القمر المرئي
    _sunGroup?.position.set(spec.sunPos[0], spec.sunPos[1], spec.sunPos[2]);
    _sunCoreMat?.color.setHex(spec.core);
    _sunCoronaMat?.color.setHex(spec.corona);

    // السحاب
    _cloudMat?.color.setHex(spec.cloud);

    // النجوم: طبقة حادّة + هالة توهّج
    _starBaseOpacity = spec.starOpacity;
    _starMat?.opacity = spec.starOpacity;
    _starHaloMat?.opacity = spec.starOpacity * starField.haloOpacityRatio;
    final bool starsOn = spec.starOpacity > 0.01;
    _starPoints?.visible = starsOn;
    _starHalo?.visible = starsOn;
  }

  /// 🎞️ يبدأ انسيابًا سريعًا من اللوحة المعروضة الآن إلى اللوحة الهدف.
  void _startTransitionTo(PhaseSpec target) {
    _tweenFrom = _appliedSpec ?? target;
    _tweenTo = target;
    _tweenStartMs = _clock.elapsedMilliseconds.toDouble();
  }

  /// 🎞️ يتابع انسياب التبديل اليدوي (يُنادى كل إطار ما دام الانسياب جاريًا).
  void _advanceTransition() {
    final PhaseSpec? from = _tweenFrom;
    final PhaseSpec? to = _tweenTo;
    if (from == null || to == null) return;

    final double raw = (_clock.elapsedMilliseconds - _tweenStartMs) / _tweenMs;
    final double t = raw < 0.0 ? 0.0 : (raw > 1.0 ? 1.0 : raw);

    if (t >= 1.0) {
      _applySpec(to);
      _tweenTo = null;
      _tweenFrom = null;
      return;
    }
    _applySpec(lerpSpec(from, to, _easeInOut(t)));
  }

  /// تنعيم الحركة: هادئة في البداية والنهاية، أسرع في المنتصف.
  double _easeInOut(double t) =>
      t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2;

  /// 🔁 يدوّر وضع الإضاءة: تلقائي ← فجر ← ظهيرة ← ليل ← تلقائي ...
  /// التبديل يتم بانسياب سريع ([kManualTransitionSeconds]) لا بقفزة.
  void _cycleLightMode() {
    setState(() {
      _lightMode = DayLightMode
          .values[(_lightMode.index + 1) % DayLightMode.values.length];
    });
    _storage.setDayLightMode(_lightMode.index);
    _startTransitionTo(_targetSpec());
  }

  // =========================================================================
  // 🌿 2. SCULPTED HIGH-CONTRAST TERRAIN & FINE VOLUMETRIC MEADOW
  // =========================================================================

  // ملاحظة محفوظة عن three_dart: `texture.repeat` لا يعمل — الظلّال يعرّف
  // `uvTransform` لكن المُصيِّر لا ينسخ مصفوفة الخامة إليه، فتظهر الخامة بمقياس
  // ١:١. تكرار الخامة يُضرب على إحداثيات UV للهندسة نفسها. الأرض الحالية تأتي
  // بتكرارها محسوبًا داخل المولّد، فلا حاجة لدالة تكرار هنا.

  /// الجزيرة كاملة من مشهد `PP_FreeLowPolyForest_v3.0`.
  ///
  /// القوالب السبعة عشر تُحمَّل **مرة واحدة**، ثم كل صف في [kNatureInstances]
  /// يُنتج نسخة بمصفوفته — ٢٤٥ نسخة، ٢٧٩ ألف مثلث. لو سُطّحت الأصول في ملف
  /// واحد لصار الحجم ٤٥–٧٢ م.ب؛ النسخ تشترك في الهندسة والخامة فتبقى ~٢ م.ب.
  ///
  /// المصفوفات **عمودية** (ترتيب glTF)، فتُنسخ في `Matrix4.elements` مباشرةً
  /// بلا تبديل. والنسخة تُطبَّع بمصفوفة العالم الكاملة: كل التحويلات (الدوران
  /// والمقياس الموحّد ١٫٢٥٧٧٥ أو ١٫٥٥٢٢٤) محسوبة في المولّد، فلا حساب هنا.
  ///
  /// المواد معالَجة مثل موديلات الجزر الطافية: وجهان (المرج سطح مفتوح يُرى من
  /// تحت عند أقصى تصغير)، ومعدن صفر (لا خريطة بيئة في المشهد فيسودّ)، ووهج
  /// رمادي محايد لا أخضر.
  /// تصغير مجسّمات البيئة وحدها — لا بلاطات الأرض ولا البحيرات — كي تبقى
  /// الجنة فسيحة: الجبال ٠٫٨٠، الشجر والصخور ٠٫٨٥. تصغير البلاطة يفتح فجوة
  /// في المرج، لأن الأرض مرصوفة بها بلا تراكب.
  ///
  /// المفتاح هو فهرس الشبكة في `kNatureMeshPaths`. التصغير يضرب الأعمدة
  /// الثلاثة للمصفوفة (٠–٢، ٤–٦، ٨–١٠) ويترك عمود الترجمة (١٢–١٤) كما هو،
  /// فتنكمش الشجرة حول جذعها ولا تتحرك من موضعها. أصول هذه المجسّمات عند
  /// القاعدة (min.y = 0 في كل ملف)، فلا تطفو ولا تُدفن بعد التصغير.
  /// Lake-shore GLB contains a 0..3.51 local-Y relief field. Its original
  /// instance transforms lifted the 95th-percentile shore vertices 1.8–2.3
  /// units above the water and peaks 2.6–3.3 units above it. Compress only the
  /// local vertical axis around the existing buried base; keep XZ footprint
  /// and each lake's water plane unchanged.
  static const double _kLakeShoreVerticalScale = 0.45;

  static const Map<int, double> _kNatureScale = {
    0: 0.72, // birch_a
    1: 0.72, // birch_b
    2: 0.62, // mountain_a
    3: 0.62, // mountain_b
    11: 0.72, // rock_moss_a
    12: 0.72, // rock_moss_b
    13: 0.72, // rock_pile_a
    14: 0.72, // rock_pile_b
    15: 0.72, // tree_a
    16: 0.72, // tree_b
  };

  /// مؤشرات الشبكات التي تتمايل في البيئة: البتولا (0، 1) والشجرتان (15، 16).
  /// الجبال والصخور والمرج لا تعرف التمايل، والبحيرات سطح ماء ساكن.
  static const Set<int> _kNatureSwayMeshes = {0, 1, 15, 16};

  /// Loads each ground GLB once and keeps its parsed scene as an immutable
  /// template. Failed loads are evicted so a later attempt can retry.
  Future<dynamic> _loadGroundGltfCached(String path) async {
    final cached = _groundGltfCache[path];
    if (cached != null) return await cached;

    _recordPrototypeDiagnostic('GROUND GLB START $path | loader=rootBundle');
    // Use the same AssetBundle + GLTFLoader.parse path that is already proven
    // by the floating-island pack. Direct GLTFLoader.loadAsync uses the
    // browser FileLoader/XHR path; on GitHub Pages it has previously remained
    // pending, which prevents the main-island ground build from ever reaching
    // Terrain Core activation.
    final pending = _loadNaturePackGlb(path);
    _groundGltfCache[path] = pending;
    try {
      final gltf = await pending;
      _recordPrototypeDiagnostic(
        'GROUND GLB READY $path | scene=parsed',
      );
      return gltf;
    } catch (error) {
      _recordPrototypeDiagnostic('GROUND GLB ERROR $path | $error');
      if (identical(_groundGltfCache[path], pending)) {
        _groundGltfCache.remove(path);
      }
      rethrow;
    }
  }

  Future<void> _buildNatureIsland(
    three.Group parent, {
    bool groundOnly = false,
    bool deferGroundReconcile = false,
    Set<three.BufferGeometry>? ownedGroundGeometries,
  }) async {
    final buildWatch = Stopwatch()..start();
    _logStartup('nature_build:' +
        (groundOnly ? 'ground:start' : 'environment:start'));
    if (groundOnly) _groundSurfaceMeshes.clear();
    if (!groundOnly) {
      _natureBaseAnchors.clear();
      _natureMountainSurface = null;
      _natureLakeShoreSurface = null;
      _natureLakeWaterSurface = null;
      _natureLakeWaterMeshes.clear();
      _natureLakeWaterMaterial = null;
    }
    final mountainTriangles = <MainIslandGroundTriangle>[];
    final lakeShoreTriangles = <MainIslandGroundTriangle>[];
    final lakeWaterTriangles = <MainIslandGroundTriangle>[];
    // Path instances are collected after sculpting and converted to a small
    // number of world-space batches. The source GLB remains a temporary shape
    // reference; it no longer creates one render object per placement.
    final pathBatchSources = <three.Mesh>[];
    final rowsByMesh = <int, List<List<double>>>{};
    for (final row in kNatureInstances) {
      rowsByMesh.putIfAbsent(row[0].toInt(), () => <List<double>>[]).add(row);
    }

    // Bring lake surfaces in first instead of waiting behind every
    // sequential tree/rock GLB load.
    final loadOrder = groundOnly
        ? const <int>[10]
        : const <int>[7, 6, 2, 3, 0, 1, 4, 5, 11, 12, 13, 14, 15, 16];
    for (final i in loadOrder) {
      final isGroundMesh = i >= 8 && i <= 10;
      if (groundOnly != isGroundMesh) continue;
      // Meadow indices 8/9 are legacy repeated floor tiles. The visible
      // meadow is now one Terrain Core mesh; only the authored path (10)
      // remains as a distinct walkable overlay.
      if (groundOnly && (i == 8 || i == 9)) continue;
      // Meadow and path reference GLBs are the visible ground source.
      final rows = rowsByMesh[i];
      if (rows == null || rows.isEmpty) continue;
      try {
        if (groundOnly && i == 10) {
          // Exact authored path geometry is embedded as data. Keep all 50
          // placement matrices, their rotations/scales and the source mesh
          // footprint, but eliminate both meadow-path GLB runtime loads.
          final geometry = three.BufferGeometry()
            ..setAttribute(
              'position',
              three.Float32BufferAttribute(
                Float32Array.from(kMeadowPathPositions),
                3,
              ),
            )
            ..setAttribute(
              'uv',
              three.Float32BufferAttribute(
                Float32Array.from(kMeadowPathUvs),
                2,
              ),
            )
            ..setIndex(kMeadowPathIndices)
            ..computeVertexNormals();
          final material = three.MeshBasicMaterial({
            'color': kMainMeadowPathTint,
            'side': three.DoubleSide,
          });
          final source = three.Mesh(geometry, material)
            ..name = 'jannati_procedural_path_source';
          for (final row in rows) {
            final matrix = three.Matrix4();
            final elements = matrix.elements;
            for (var k = 0; k < 16; k++) {
              elements[k] = row[k + 1];
            }
            for (final k in const [0, 1, 2, 4, 5, 6, 8, 9, 10]) {
              elements[k] *= kMainMeadowPathFootprintScale;
            }
            final copy = three.Mesh(source.geometry, material);
            copy.applyMatrix4(matrix);
            copy.updateMatrixWorld(true);
            await _sculptGroundInstance(
              copy,
              10,
              ownedGeometries: ownedGroundGeometries,
            );
            copy.updateMatrixWorld(true);
            pathBatchSources.add(copy);
            await Future<void>.delayed(Duration.zero);
            if (_disposed) return;
          }
          source.geometry?.dispose();
          // The placed meshes share this material; keep it alive for rendering.
          _recordPrototypeDiagnostic(
            'PROCEDURAL PATH SOURCE | instances=${rows.length} '
            'sourceVertices=${kMeadowPathPositions.length ~/ 3} '
            'sourceTriangles=${kMeadowPathIndices.length ~/ 3} '
            'runtimeGLB=disabled layout=authored-placement-matrices',
          );
          continue;
        }
        final originalPath = kNatureMeshPaths[i];
        final referencePath = groundOnly ? kReferenceMeadowAssetPath(i) : null;
        dynamic gltf;
        var usedReferenceAsset = false;
        if (referencePath != null && kUseReferenceMeadowAssets) {
          try {
            gltf = groundOnly
                ? await _loadGroundGltfCached(referencePath)
                : await three_jsm.GLTFLoader()
                    .loadAsync(_prototypeModelAssetPath(referencePath))
                    .timeout(const Duration(seconds: 30));
            usedReferenceAsset = gltf?['scene'] != null;
          } catch (error) {
            debugPrint('⚠️ reference meadow fallback for $referencePath: $error');
          }
        }
        if (gltf?['scene'] == null) {
          gltf = groundOnly
              ? await _loadGroundGltfCached(originalPath)
              : await three_jsm.GLTFLoader()
                  .loadAsync(_prototypeModelAssetPath(originalPath))
                  .timeout(const Duration(seconds: 30));
          usedReferenceAsset = false;
        }
        if (_disposed) return;
        final path = usedReferenceAsset ? referencePath! : originalPath;
        // Keep the parsed GLTF scene as the immutable template. Clone each
        // placed instance once below; an extra scene-level clone here caused
        // the ground meshes to pass through two clone layers before rendering.
        final scene = gltf?['scene'];

        if (scene == null) {
          debugPrint('⚠️ nature island scene is null: $path');
          continue;
        }

        void configureMaterials(three.Object3D target) {
          target.traverse((child) {
            if (child is! three.Mesh) return;
            final materials = child.material is List
                ? child.material as List
                : [child.material];
            for (final mat in materials) {
              if (mat == null) continue;
              mat.side = three.DoubleSide;
              mat.metalness = 0.0;
              mat.emissive?.setHex(0x0C0C0C);

              final groundTint = switch (i) {
                8 || 9 => kMainMeadowTint,
                10 => kMainMeadowPathTint,
                _ => null,
              };
              if (usedReferenceAsset && i == 10 && mat.name == 'nature_side') {
                mat.color?.setHex(kMainMeadowPathSideTint);
              } else if (usedReferenceAsset && groundTint != null) {
                mat.color?.setHex(groundTint);
              }
              mat.needsUpdate = true;
            }
          });
        }

        // Ground placements share one private material clone per source
        // material. Cloning a material for every placed tile multiplied GPU
        // material state without changing its appearance; keep the GLTF
        // template isolated while reusing the same styled material instances.
        final groundMaterialCopies = <Object, dynamic>{};
        dynamic sharedGroundMaterial(dynamic source) {
          if (source == null) return null;
          final material = source;
          final key = material as Object;
          final cached = groundMaterialCopies[key];
          if (cached != null) return cached;
          final clone = (material as dynamic).clone();
          groundMaterialCopies[key] = clone;
          return clone;
        }

        // Environment assets retain their established shared-material path.
        if (!groundOnly) configureMaterials(scene);
        makeTexturesUploadable(scene);
        makeModelCloneable(scene);

        if (_kNatureSwayMeshes.contains(i)) {
          installModelSway(
            scene,
            amplitudeFraction: kNatureSwayFraction,
            clock: _swayClock,
          );
        }

        var footprintMinX = double.infinity, footprintMaxX = double.negativeInfinity;
        var footprintMinY = double.infinity, footprintMaxY = double.negativeInfinity;
        var footprintMinZ = double.infinity, footprintMaxZ = double.negativeInfinity;
        var footprintMeshes = 0, footprintVertices = 0, footprintTriangles = 0;
        for (final row in rows) {
          final matrix = three.Matrix4();
          final elements = matrix.elements;
          for (var k = 0; k < 16; k++) {
            elements[k] = row[k + 1];
          }
          final squeeze = _kNatureScale[i] ?? 1.0;
          if (squeeze != 1.0) {
            for (final k in const [0, 1, 2, 4, 5, 6, 8, 9, 10]) {
              elements[k] = elements[k] * squeeze;
            }
          }
          if (!groundOnly && i == 6) {
            // Preserve the measured buried base while reducing protruding
            // shore stones. Scale the local-Y basis, not the instance origin.
            for (final k in const [4, 5, 6]) {
              elements[k] *= _kLakeShoreVerticalScale;
            }
          }
          if (groundOnly && i == 10) {
            for (final k in const [0, 1, 2, 8, 9, 10]) {
              elements[k] *= kMainMeadowPathFootprintScale;
            }
          }
          for (final shift in kCelestialPropShifts) {
            if (shift[0].toInt() != i) continue;
            if ((elements[12] - shift[1]).abs() > 0.01) continue;
            if ((elements[14] - shift[2]).abs() > 0.01) continue;
            elements[12] = shift[3];
            elements[14] = shift[4];
          }

          final copy = scene.clone(true);
          final baseVertexSamples = <List<double>>[];
          if (groundOnly) {
            // Object3D.clone shares template materials. Reuse one private,
            // palette-configured clone per source material across all ground
            // placements instead of allocating a duplicate for every tile.
            copy.traverse((child) {
              if (child is! three.Mesh) return;
              final material = child.material;
              child.material = material is List
                  ? material.map(sharedGroundMaterial).toList()
                  : sharedGroundMaterial(material);
            });
            configureMaterials(copy);
          }
          copy.applyMatrix4(matrix);
          if (usedReferenceAsset) {
            copy.position.y += referenceMeadowVerticalCompensation(i);
          }
          copy.updateMatrixWorld(true);
          if (groundOnly) {
            // Sculpt in world-space so adjacent GLB pieces share one coherent
            // deterministic landform instead of repeating local sine waves.
            await _sculptGroundInstance(
              copy,
              i,
              ownedGeometries: ownedGroundGeometries,
            );
            copy.updateMatrixWorld(true);
          }
          // Capture the real world-space footprint after instance transforms,
          // reference compensation, path scaling and ground sculpting.
          // Path placements do not feed nature-anchor diagnostics. Avoid a second
          // full vertex transform pass over all 50 path copies after sculpting.
          if (!(groundOnly && i == 10)) {
          copy.traverse((node) {
            if (node is! three.Mesh) return;
            final geometry = node.geometry;
            if (geometry == null) return;
            final position = geometry.getAttribute('position');
            if (position == null || position.count == 0) return;
            node.updateMatrixWorld(true);
            final world = node.matrixWorld.elements;
            footprintMeshes++;
            footprintVertices = (footprintVertices + position.count).toInt();
            final index = geometry.index;
            footprintTriangles = (footprintTriangles + ((index == null ? position.count : index.count).toInt() ~/ 3)).toInt();
            for (var vertex = 0; vertex < position.count; vertex++) {
              final x = position.getX(vertex), y = position.getY(vertex), z = position.getZ(vertex);
              final wx = world[0] * x + world[4] * y + world[8] * z + world[12];
              final wy = world[1] * x + world[5] * y + world[9] * z + world[13];
              final wz = world[2] * x + world[6] * y + world[10] * z + world[14];
              if (wx < footprintMinX) footprintMinX = wx;
              if (wx > footprintMaxX) footprintMaxX = wx;
              if (wy < footprintMinY) footprintMinY = wy;
              if (wy > footprintMaxY) footprintMaxY = wy;
              if (wz < footprintMinZ) footprintMinZ = wz;
              if (wz > footprintMaxZ) footprintMaxZ = wz;
              if (const <int>{0, 1, 4, 5, 11, 12, 13, 14, 15, 16}.contains(i)) {
                baseVertexSamples.add(<double>[wx, wy, wz]);
              }
            }
            if (const <int>{2, 3, 6, 7}.contains(i)) {
              final meshIndex = geometry.index;
              final triangleCount =
                  (meshIndex == null ? position.count : meshIndex.count).toInt();
              three.Vector3 transformedVertex(int vertexIndex) {
                final vx = position.getX(vertexIndex);
                final vy = position.getY(vertexIndex);
                final vz = position.getZ(vertexIndex);
                return three.Vector3(
                  world[0] * vx + world[4] * vy + world[8] * vz + world[12],
                  world[1] * vx + world[5] * vy + world[9] * vz + world[13],
                  world[2] * vx + world[6] * vy + world[10] * vz + world[14],
                );
              }
              final target = i == 2 || i == 3
                  ? mountainTriangles
                  : i == 6
                      ? lakeShoreTriangles
                      : lakeWaterTriangles;
              for (var offset = 0; offset + 2 < triangleCount; offset += 3) {
                final ia = meshIndex == null
                    ? offset
                    : meshIndex.getX(offset)!.toInt();
                final ib = meshIndex == null
                    ? offset + 1
                    : meshIndex.getX(offset + 1)!.toInt();
                final ic = meshIndex == null
                    ? offset + 2
                    : meshIndex.getX(offset + 2)!.toInt();
                final a = transformedVertex(ia);
                final b = transformedVertex(ib);
                final d = transformedVertex(ic);
                target.add(MainIslandGroundTriangle(
                  a.x, a.y, a.z,
                  b.x, b.y, b.z,
                  d.x, d.y, d.z,
                ));
              }
            }
          });
          }
          if (baseVertexSamples.isNotEmpty) {
            var lowestY = double.infinity;
            for (final vertex in baseVertexSamples) {
              if (vertex[1] < lowestY) lowestY = vertex[1];
            }
            var baseX = 0.0, baseZ = 0.0;
            var baseVertexCount = 0;
            for (final vertex in baseVertexSamples) {
              if (vertex[1] > lowestY + 0.08) continue;
              baseX += vertex[0];
              baseZ += vertex[2];
              baseVertexCount++;
            }
            if (baseVertexCount > 0) {
              _natureBaseAnchors.putIfAbsent(i, () => <List<double>>[]).add(
                <double>[baseX / baseVertexCount, lowestY, baseZ / baseVertexCount],
              );
            }
          }
          if (i == 10) {
            copy.traverse((child) {
              if (child is three.Mesh) pathBatchSources.add(child);
            });
          } else if (i == 8 || i == 9) {
            copy.traverse((child) {
              if (child is three.Mesh) {
                _groundSurfaceMeshes.add((
                  mesh: child,
                  kind: MainIslandGroundKind.meadow,
                ));
              }
            });
          }
          if (!groundOnly && i == 7) {
            copy.traverse((node) {
              if (node is! three.Mesh) return;
              _natureLakeWaterMeshes.add(node);
              final liquidMaterial = _natureLakeWaterMaterial;
              if (liquidMaterial != null) node.material = liquidMaterial;
            });
            _recordPrototypeDiagnostic(
              'LAKE LIQUID ATTACH | meshes=${_natureLakeWaterMeshes.length} '
              'animated=${_natureLakeWaterMaterial != null}',
            );
          }
          if (!(groundOnly && i == 10)) parent.add(copy);
          // Yield between placed path instances so browser input and paint can
          // run during the multi-instance sculpt pass.
          if (groundOnly && i == 10) {
            await Future<void>.delayed(Duration.zero);
          }
        }
        final footprintDiagnostic =
            'NATURE FOOTPRINT | index=$i instances=${rows.length} meshes=$footprintMeshes '
            'vertices=$footprintVertices triangles=$footprintTriangles '
            'X=${footprintMinX.toStringAsFixed(2)}..${footprintMaxX.toStringAsFixed(2)} '
            'Y=${footprintMinY.toStringAsFixed(2)}..${footprintMaxY.toStringAsFixed(2)} '
            'Z=${footprintMinZ.toStringAsFixed(2)}..${footprintMaxZ.toStringAsFixed(2)} '
            'asset=$path';
        _natureFootprintDiagnostics[i] = footprintDiagnostic;
        _recordPrototypeDiagnostic(footprintDiagnostic);
        debugPrint('🏝 nature ${rows.length}× $path');
        await Future<void>.delayed(Duration.zero);
      } catch (error, stack) {
        debugPrint('⚠️ nature island failed at mesh index $i: $error\n$stack');
      }
    }
    if (groundOnly && pathBatchSources.isNotEmpty) {
      _buildBatchedMainIslandPaths(
        parent,
        pathBatchSources,
        ownedGroundGeometries,
      );
    }
    if (!groundOnly) {
      if (mountainTriangles.isNotEmpty) {
        _natureMountainSurface = MainIslandGroundSurface(
          outline: kNatureOutline,
          triangles: mountainTriangles,
        );
      }
      if (lakeShoreTriangles.isNotEmpty) {
        _natureLakeShoreSurface = MainIslandGroundSurface(
          outline: kNatureOutline,
          triangles: lakeShoreTriangles,
        );
      }
      if (lakeWaterTriangles.isNotEmpty) {
        _natureLakeWaterSurface = MainIslandGroundSurface(
          outline: kNatureOutline,
          triangles: lakeWaterTriangles,
        );
      }
    }
    if (!groundOnly && _groundSurface != null) {
      // Environment GLBs and the ground sampler load independently; refresh
      // base diagnostics when the last side becomes available.
      _auditNatureInstanceAnchors();
    }
    if (groundOnly && !deferGroundReconcile) {
      await _captureMainIslandGroundSurface();
    }
    debugPrint(
      '🏝 nature ${groundOnly ? 'ground' : 'environment'} ready | '
      'groundOnly=$groundOnly copies=${kNatureInstances.length}',
    );
    _logStartup('nature_build:' +
        (groundOnly ? 'ground:done ' : 'environment:done ') +
        buildWatch.elapsedMilliseconds.toString() + 'ms');
  }


  /// Screens fixed nature-instance origins against the sampled meadow and
  /// planning masks. This is deliberately not a mesh-collision test: the
  /// matrix origin is not guaranteed to be the asset's geometric root.
  void _auditNatureInstanceAnchors() {
    final surface = _groundSurface;
    if (surface == null) return;
    const auditedIndices = <int>{0, 1, 4, 5, 11, 12, 13, 14, 15, 16};
    final rows = <int, List<List<double>>>{};
    for (final row in kNatureInstances) {
      final index = row[0].toInt();
      if (!auditedIndices.contains(index)) continue;
      rows.putIfAbsent(index, () => <List<double>>[]).add(row);
    }
    _natureAnchorDiagnostics.clear();
    _natureBaseDiagnostics.clear();
    _grassBBaseDiagnostics.clear();
    for (final index in auditedIndices) {
      final instances = rows[index] ?? const <List<double>>[];
      var sampled = 0, noMeadow = 0, mountainMaskHits = 0, lakeMaskHits = 0;
      double? minAnchorDelta, maxAnchorDelta, nearestMountainClearance,
          nearestLakeClearance;
      for (final row in instances) {
        final x = row[13], anchorY = row[14], z = row[15];
        final groundY = surface.heightAt(x, z);
        if (groundY == null) {
          noMeadow++;
        } else {
          sampled++;
          final delta = anchorY - groundY;
          minAnchorDelta = minAnchorDelta == null || delta < minAnchorDelta
              ? delta : minAnchorDelta;
          maxAnchorDelta = maxAnchorDelta == null || delta > maxAnchorDelta
              ? delta : maxAnchorDelta;
        }
        for (final mountain in kNatureMountains) {
          final dx = x - mountain[0], dz = z - mountain[1];
          final clearance = sqrt(dx * dx + dz * dz) - mountain[2];
          if (clearance <= 0) mountainMaskHits++;
          if (nearestMountainClearance == null ||
              clearance < nearestMountainClearance) {
            nearestMountainClearance = clearance;
          }
        }
        for (final lake in kNatureLakes) {
          final dx = x - lake[0], dz = z - lake[1];
          final clearance = sqrt(dx * dx + dz * dz) - lake[3];
          if (clearance <= 0) lakeMaskHits++;
          if (nearestLakeClearance == null ||
              clearance < nearestLakeClearance) {
            nearestLakeClearance = clearance;
          }
        }
      }
      final label = kNatureMeshPaths[index].split('/').last;
      _natureAnchorDiagnostics[index] =
          'NATURE ANCHOR | index=$index asset=$label instances=${instances.length} '
          'meadow-sampled=$sampled no-meadow=$noMeadow '
          'anchor-minus-groundY=${minAnchorDelta?.toStringAsFixed(2) ?? "n/a"}..'
          '${maxAnchorDelta?.toStringAsFixed(2) ?? "n/a"} '
          'mountain-circle-hits=$mountainMaskHits '
          'lake-shore-circle-hits=$lakeMaskHits '
          'nearest-mountain-clearance=${nearestMountainClearance?.toStringAsFixed(2) ?? "n/a"} '
          'nearest-lake-clearance=${nearestLakeClearance?.toStringAsFixed(2) ?? "n/a"}';
      final baseAnchors = _natureBaseAnchors[index] ?? const <List<double>>[];
      var baseSampled = 0, baseNoMeadow = 0;
      var mountainSampled = 0, shoreSampled = 0, waterSampled = 0;
      double? minBaseY, maxBaseY, minBaseDelta, maxBaseDelta;
      double? minMountainDelta, maxMountainDelta;
      double? minShoreDelta, maxShoreDelta;
      double? minWaterDelta, maxWaterDelta;
      var baseInstanceNumber = 0;
      for (final base in baseAnchors) {
        baseInstanceNumber++;
        final baseX = base[0], baseY = base[1], baseZ = base[2];
        minBaseY = minBaseY == null || baseY < minBaseY ? baseY : minBaseY;
        maxBaseY = maxBaseY == null || baseY > maxBaseY ? baseY : maxBaseY;
        final groundY = surface.heightAt(baseX, baseZ);
        if (groundY == null) {
          baseNoMeadow++;
          continue;
        }
        baseSampled++;
        final delta = baseY - groundY;
        minBaseDelta = minBaseDelta == null || delta < minBaseDelta
            ? delta : minBaseDelta;
        maxBaseDelta = maxBaseDelta == null || delta > maxBaseDelta
            ? delta : maxBaseDelta;
        if (index == 5) {
          _grassBBaseDiagnostics.add(
            'GRASS B BASE | instance=$baseInstanceNumber '
            'X=${baseX.toStringAsFixed(2)} Z=${baseZ.toStringAsFixed(2)} '
            'baseY=${baseY.toStringAsFixed(3)} '
            'groundY=${groundY.toStringAsFixed(3)} '
            'delta=${delta.toStringAsFixed(3)}',
          );
        }
        final mountainY = _natureMountainSurface?.heightAt(baseX, baseZ);
        if (mountainY != null) {
          mountainSampled++;
          final value = baseY - mountainY;
          minMountainDelta = minMountainDelta == null || value < minMountainDelta
              ? value : minMountainDelta;
          maxMountainDelta = maxMountainDelta == null || value > maxMountainDelta
              ? value : maxMountainDelta;
        }
        final shoreY = _natureLakeShoreSurface?.heightAt(baseX, baseZ);
        if (shoreY != null) {
          shoreSampled++;
          final value = baseY - shoreY;
          minShoreDelta = minShoreDelta == null || value < minShoreDelta
              ? value : minShoreDelta;
          maxShoreDelta = maxShoreDelta == null || value > maxShoreDelta
              ? value : maxShoreDelta;
        }
        final waterY = _natureLakeWaterSurface?.heightAt(baseX, baseZ);
        if (waterY != null) {
          waterSampled++;
          final value = baseY - waterY;
          minWaterDelta = minWaterDelta == null || value < minWaterDelta
              ? value : minWaterDelta;
          maxWaterDelta = maxWaterDelta == null || value > maxWaterDelta
              ? value : maxWaterDelta;
        }
      }
      _natureBaseDiagnostics[index] =
          'NATURE MESH BASE | index=$index asset=$label '
          'instances=${baseAnchors.length} base-sampled=$baseSampled '
          'base-no-meadow=$baseNoMeadow '
          'lowest-worldY=${minBaseY?.toStringAsFixed(2) ?? "n/a"}..'
          '${maxBaseY?.toStringAsFixed(2) ?? "n/a"} '
          'base-minus-groundY=${minBaseDelta?.toStringAsFixed(2) ?? "n/a"}..'
          '${maxBaseDelta?.toStringAsFixed(2) ?? "n/a"} '
          'mountain-top=$mountainSampled '
          'base-minus-mountainY=${minMountainDelta?.toStringAsFixed(2) ?? "n/a"}..'
          '${maxMountainDelta?.toStringAsFixed(2) ?? "n/a"} '
          'lake-shore=$shoreSampled '
          'base-minus-shoreY=${minShoreDelta?.toStringAsFixed(2) ?? "n/a"}..'
          '${maxShoreDelta?.toStringAsFixed(2) ?? "n/a"} '
          'lake-water=$waterSampled '
          'base-minus-waterY=${minWaterDelta?.toStringAsFixed(2) ?? "n/a"}..'
          '${maxWaterDelta?.toStringAsFixed(2) ?? "n/a"}';
    }
  }

  /// Refines terrain faces that could bridge the river's relief transition.
  /// The source GLBs stay immutable; UVs are interpolated and normals are
  /// recomputed after the shared world-space height profile is applied.
  three.BufferGeometry _refineGroundGeometryForRiver(
    three.BufferGeometry source,
    Float32Array world, {
    bool refineWholeSurface = false,
    double maximumEdgeLength = 1.25,
  }) {
    final position = source.getAttribute('position');
    if (position == null || position.count < 3) return source;
    final uv = source.getAttribute('uv');
    // Most authored path pieces are nowhere near the river. Reject those
    // pieces using a cheap world-space AABB test before allocating triangle
    // objects or querying the route's nearest sample for every face.
    if (!refineWholeSurface) {
      var routeMinX = double.infinity;
      var routeMaxX = double.negativeInfinity;
      var routeMinZ = double.infinity;
      var routeMaxZ = double.negativeInfinity;
      for (final point in kCelestialRiverControlPoints) {
        routeMinX = min(routeMinX, point[0]).toDouble();
        routeMaxX = max(routeMaxX, point[0]).toDouble();
        routeMinZ = min(routeMinZ, point[1]).toDouble();
        routeMaxZ = max(routeMaxZ, point[1]).toDouble();
      }
      final routeMargin =
          _mainIslandTerrainProfile.riverChannelHalfWidth +
          _mainIslandTerrainProfile.riverChannelFadeWidth +
          kCelestialRiverKerbFootEdge + maximumEdgeLength;
      routeMinX -= routeMargin;
      routeMaxX += routeMargin;
      routeMinZ -= routeMargin;
      routeMaxZ += routeMargin;

      var meshMinX = double.infinity;
      var meshMaxX = double.negativeInfinity;
      var meshMinZ = double.infinity;
      var meshMaxZ = double.negativeInfinity;
      for (var vertex = 0; vertex < position.count; vertex++) {
        final x = position.getX(vertex);
        final y = position.getY(vertex);
        final z = position.getZ(vertex);
        final worldX =
            world[0] * x + world[4] * y + world[8] * z + world[12];
        final worldZ =
            world[2] * x + world[6] * y + world[10] * z + world[14];
        meshMinX = min(meshMinX, worldX).toDouble();
        meshMaxX = max(meshMaxX, worldX).toDouble();
        meshMinZ = min(meshMinZ, worldZ).toDouble();
        meshMaxZ = max(meshMaxZ, worldZ).toDouble();
      }
      if (meshMaxX < routeMinX || meshMinX > routeMaxX ||
          meshMaxZ < routeMinZ || meshMinZ > routeMaxZ) {
        return source;
      }
    }
    final sourceIndex = source.index;
    final count = sourceIndex == null ? position.count : sourceIndex.count;
    final triangles = <GroundMeshTriangle>[];

    GroundMeshVertex readVertex(int index) {
      final x = position.getX(index);
      final y = position.getY(index);
      final z = position.getZ(index);
      return GroundMeshVertex(
        x: x,
        y: y,
        z: z,
        u: uv?.getX(index) ?? 0.0,
        v: uv?.getY(index) ?? 0.0,
        worldX: world[0] * x + world[4] * y + world[8] * z + world[12],
        worldZ: world[2] * x + world[6] * y + world[10] * z + world[14],
      );
    }

    for (var offset = 0; offset + 2 < count; offset += 3) {
      final ia = sourceIndex == null
          ? offset
          : sourceIndex.getX(offset)!.toInt();
      final ib = sourceIndex == null
          ? offset + 1
          : sourceIndex.getX(offset + 1)!.toInt();
      final ic = sourceIndex == null
          ? offset + 2
          : sourceIndex.getX(offset + 2)!.toInt();
      triangles.add(
        GroundMeshTriangle(readVertex(ia), readVertex(ib), readVertex(ic)),
      );
    }

    final refined = RiverGroundTessellator.refine(
      triangles: triangles,
      corridorQuery: (x, z) {
        if (refineWholeSurface) {
          return (distance: 0.0, radius: 100000.0);
        }
        final nearest = kCelestialRiverRoute.nearestSampleTo(x, z);
        final radius = max(
          _mainIslandTerrainProfile.riverChannelHalfWidth +
              _mainIslandTerrainProfile.riverChannelFadeWidth,
          kCelestialRiverRoute.halfWidthAt(nearest.sample.s) +
              kCelestialRiverKerbFootEdge,
        ).toDouble();
        return (distance: nearest.distance, radius: radius);
      },
      maximumEdgeLength: maximumEdgeLength,
      maximumDepth: 4,
    );
    if (refined.refinedSourceTriangles == 0) return source;

    final positions = <double>[];
    final uvs = <double>[];
    final indices = <int>[];
    final vertexIndices = <String, int>{};
    int indexFor(GroundMeshVertex vertex) {
      final key = [
        vertex.x.toStringAsPrecision(9),
        vertex.y.toStringAsPrecision(9),
        vertex.z.toStringAsPrecision(9),
        vertex.u.toStringAsPrecision(9),
        vertex.v.toStringAsPrecision(9),
      ].join('|');
      final existing = vertexIndices[key];
      if (existing != null) return existing;
      final index = positions.length ~/ 3;
      vertexIndices[key] = index;
      positions.addAll([vertex.x, vertex.y, vertex.z]);
      if (uv != null) uvs.addAll([vertex.u, vertex.v]);
      return index;
    }

    for (final triangle in refined.triangles) {
      indices
        ..add(indexFor(triangle.a))
        ..add(indexFor(triangle.b))
        ..add(indexFor(triangle.c));
    }

    final output = three.BufferGeometry();
    output.setAttribute(
      'position',
      three.Float32BufferAttribute(Float32Array.from(positions), 3),
    );
    if (uv != null) {
      output.setAttribute(
        'uv',
        three.Float32BufferAttribute(Float32Array.from(uvs), 2),
      );
    }
    output.setIndex(indices);
    output.computeVertexNormals();
    return output;
  }

  /// Applies one deterministic, coast-aware terrain profile to a private
  /// clone. Sampling in world space keeps adjacent placed GLBs coherent.
  Future<void> _sculptGroundInstance(
    three.Object3D root,
    int meshIndex, {
    Set<three.BufferGeometry>? ownedGeometries,
  }) async {
    final meshes = <three.Mesh>[];
    root.traverse((child) {
      if (child is three.Mesh) meshes.add(child);
    });
    for (final child in meshes) {
      final sourceGeometry = child.geometry;
      if (sourceGeometry == null) continue;
      var geometry = sourceGeometry.clone();
      ownedGeometries?.add(geometry);
      child.updateMatrixWorld(true);
      final world = child.matrixWorld.elements;
      final material = child.material;
      final isSideSurface =
          material is! List && material?.name == 'nature_side';
      if (meshIndex >= 8 && meshIndex <= 10 && !isSideSurface &&
          material is! List) {
        // Keep authored path topology away from the river; only nearby pieces
        // need local subdivision to follow the channel transition.
        final isMeadow = meshIndex == 8 || meshIndex == 9;
        final firstPass = _refineGroundGeometryForRiver(
          geometry,
          world,
          maximumEdgeLength: isMeadow ? 4.5 : 3.5,
        );
        if (!identical(firstPass, geometry)) {
          ownedGeometries?.remove(geometry);
          geometry.dispose();
          geometry = firstPass;
          ownedGeometries?.add(geometry);
        }
        if (isMeadow) {
          final riverPass = _refineGroundGeometryForRiver(
            geometry,
            world,
            maximumEdgeLength: 1.25,
          );
          if (!identical(riverPass, geometry)) {
            ownedGeometries?.remove(geometry);
            geometry.dispose();
            geometry = riverPass;
            ownedGeometries?.add(geometry);
          }
        }
      }
      final sourcePosition = geometry.getAttribute('position');
      if (sourcePosition == null || sourcePosition.count < 3) continue;
      final worldYPerLocalY = world[5];
      if (!worldYPerLocalY.isFinite || worldYPerLocalY.abs() < 1e-6) continue;
      final sculpted = <double>[];
      final isPath = meshIndex == 10;
      for (var vertex = 0; vertex < sourcePosition.count; vertex++) {
        final x = sourcePosition.getX(vertex);
        final y = sourcePosition.getY(vertex);
        final z = sourcePosition.getZ(vertex);
        final worldX = world[0] * x + world[4] * y + world[8] * z + world[12];
        final worldZ = world[2] * x + world[6] * y + world[10] * z + world[14];
        final worldY = world[1] * x + world[5] * y + world[9] * z + world[13];
        final coreHeight = isPath && !_isProceduralMeadowPointFast(worldX, worldZ)
            ? null
            : _mainIslandSurfaceHeightAt(worldX, worldZ);
        final targetWorldY = coreHeight != null
            ? coreHeight + 0.045
            : worldY + _mainIslandTerrainProfile.heightOffsetAt(
                worldX, worldZ, path: isPath,
              );
        sculpted
          ..add(x)
          ..add(y + (targetWorldY - worldY) / worldYPerLocalY)
          ..add(z);
        // Yield within large GLB meshes, not merely between the 50 instances.
        // This keeps the browser event loop responsive during vertex sampling.
        if ((vertex & 511) == 511) {
          await Future<void>.delayed(Duration.zero);
          if (_disposed) return;
        }
      }
      geometry.setAttribute(
        'position',
        three.Float32BufferAttribute(Float32Array.from(sculpted), 3),
      );
      geometry.computeVertexNormals();
      child.geometry = geometry;
    }
  }

  /// Returns the intentional surface exclusion at a world-space point.
  /// The fast boolean classifier handles hot paths; this detailed variant is
  /// reserved for explaining excluded samples in diagnostics.
  String? _proceduralMeadowExclusionAt(double x, double z) {
    for (final lake in kNatureLakes) {
      final dx = x - lake[0], dz = z - lake[1];
      final radius = lake[3] + 2.5;
      if (dx * dx + dz * dz <= radius * radius) return 'lake';
    }
    for (final mountain in kNatureMountains) {
      final dx = x - mountain[0], dz = z - mountain[1];
      final radius = mountain[2] + 2.5;
      if (dx * dx + dz * dz <= radius * radius) return 'mountain';
    }
    final px = (x - _kPlateauX) / (_kPlateauRadiusX + 2.0);
    final pz = (z - _kPlateauZ) / (_kPlateauRadiusZ + 2.0);
    if (px * px + pz * pz <= 1.0) return 'plateau';
    final clearance = kCelestialRiverHeadHalfWidth +
        kCelestialRiverKerbFootEdge + 2.5;
    final clearanceSquared = clearance * clearance;
    for (var i = 0; i < kCelestialRiverControlPoints.length - 1; i++) {
      final a = kCelestialRiverControlPoints[i];
      final b = kCelestialRiverControlPoints[i + 1];
      final dx = b[0] - a[0], dz = b[1] - a[1];
      final lengthSquared = dx * dx + dz * dz;
      final t = lengthSquared <= 1e-12
          ? 0.0
          : (((x - a[0]) * dx + (z - a[1]) * dz) / lengthSquared)
              .clamp(0.0, 1.0).toDouble();
      final ox = x - (a[0] + t * dx);
      final oz = z - (a[1] + t * dz);
      if (ox * ox + oz * oz < clearanceSquared) return 'river';
    }
    return null;
  }

  bool _isProceduralMeadowPointFast(double x, double z) {
    for (final lake in kNatureLakes) {
      final dx = x - lake[0], dz = z - lake[1];
      final radius = lake[3] + 2.5;
      if (dx * dx + dz * dz <= radius * radius) return true;
    }
    for (final mountain in kNatureMountains) {
      final dx = x - mountain[0], dz = z - mountain[1];
      final radius = mountain[2] + 2.5;
      if (dx * dx + dz * dz <= radius * radius) return true;
    }
    final px = (x - _kPlateauX) / (_kPlateauRadiusX + 2.0);
    final pz = (z - _kPlateauZ) / (_kPlateauRadiusZ + 2.0);
    if (px * px + pz * pz <= 1.0) return true;
    final clearance = kCelestialRiverHeadHalfWidth +
        kCelestialRiverKerbFootEdge + 2.5;
    final clearanceSquared = clearance * clearance;
    for (var i = 0; i < kCelestialRiverControlPoints.length - 1; i++) {
      final a = kCelestialRiverControlPoints[i];
      final b = kCelestialRiverControlPoints[i + 1];
      final dx = b[0] - a[0], dz = b[1] - a[1];
      final lengthSquared = dx * dx + dz * dz;
      final t = lengthSquared <= 1e-12
          ? 0.0
          : (((x - a[0]) * dx + (z - a[1]) * dz) / lengthSquared)
              .clamp(0.0, 1.0).toDouble();
      final ox = x - (a[0] + t * dx);
      final oz = z - (a[1] + t * dz);
      if (ox * ox + oz * oz < clearanceSquared) return true;
    }
    return false;
  }

  /// Classifies only solid landform footprints for meadow-mesh cutouts.
  /// The river is intentionally not a cutout: HydrologyField already carves
  /// its bed into Terrain Core and the animated water surface overlays it.
  /// Keeping that continuous riverbed avoids a costly per-vertex polyline
  /// projection and prevents an artificial dry trench beneath translucent
  /// water.
  bool _isProceduralMeadowLandformPointFast(double x, double z) {
    for (final lake in kNatureLakes) {
      final dx = x - lake[0], dz = z - lake[1];
      final radius = lake[3] + 2.5;
      if (dx * dx + dz * dz <= radius * radius) return true;
    }
    for (final mountain in kNatureMountains) {
      final dx = x - mountain[0], dz = z - mountain[1];
      final radius = mountain[2] + 2.5;
      if (dx * dx + dz * dz <= radius * radius) return true;
    }
    final px = (x - _kPlateauX) / (_kPlateauRadiusX + 2.0);
    final pz = (z - _kPlateauZ) / (_kPlateauRadiusZ + 2.0);
    return px * px + pz * pz <= 1.0;
  }

  Future<three.Mesh> _buildProceduralMeadowMesh(Set<three.BufferGeometry> ownedGeometries) async {
    final buildWatch = Stopwatch()..start();
    final source = _mainIslandTerrainCore.mesh;
    final positions = <double>[];
    _recordPrototypeDiagnostic('TERRAIN MESH BUILD START | sourceVertices=${source.vertexCount} restoredEdits=${_mainIslandTerrainWorld.edits.undoCount}');
    final colors = <double>[];
    final uvs = <double>[];
    final indices = <int>[];
    final vertexMap = <int, int>{};

    final heightRange = (_mainIslandTerrainCore.maximumHeight -
            _mainIslandTerrainCore.minimumHeight)
        .clamp(0.001, double.infinity);

    int appendVertex(int sourceIndex) {
      final existing = vertexMap[sourceIndex];
      if (existing != null) return existing;
      final v = source.vertices[sourceIndex];
      final index = positions.length ~/ 3;
      vertexMap[sourceIndex] = index;
      // Restore persisted height edits with one scalar query per vertex.
      // sampleAt() also estimates five neighbouring heights for a normal;
      // doing that for every vertex during startup multiplies the restored
      // stroke-history cost and can stall the visible terrain build. Normals
      // are rebuilt once from the completed indexed geometry below.
      final surfaceHeight = _mainIslandTerrainWorld.edits.undoCount > 0
          ? _mainIslandTerrainWorld.edits.heightAt(v.x, v.z)
          : v.y;
      positions.addAll([v.x, surfaceHeight, v.z]);
      // World-space UVs preserve one natural grass scale over the whole island.
      uvs.addAll([v.x / 34.0, v.z / 34.0]);

      final coast =
          v.biome == JannatiTerrainBiome.coast;
      final elevation = ((v.y - _mainIslandTerrainCore.minimumHeight) /
              heightRange)
          .clamp(0.0, 1.0);
      final slope = (1.0 - v.normalY.abs()).clamp(0.0, 1.0);
      // Low-frequency, deterministic modulation avoids a flat vertex tint.
      // Elevation and slope provide a restrained biome read without adding
      // another texture sample, shader, or draw call.
      // Distinct but continuous meadow biomes: lush lowlands, cooler uplands,
      // a warm coastal grass/sand transition, and exposed earthy slopes.
      // The generated seamless texture supplies fine detail; vertex colours
      // carry broad landform response without a second tiled photograph.
      final broad = sin(v.x * 0.071 + v.z * 0.043) * 0.045;
      final medium = cos(v.x * 0.19 - v.z * 0.13) * 0.025;
      final fine = sin(v.x * 0.47 + v.z * 0.39) * 0.012;
      final variation = (1.0 + broad + medium + fine).clamp(0.86, 1.12);
      final lowland = coast
          ? const [0.98, 0.91, 0.72]
          : const [0.91, 1.02, 0.82];
      final upland = coast
          ? const [0.91, 0.89, 0.76]
          : const [0.82, 0.94, 0.73];
      final slopeTint = coast
          ? const [1.02, 0.91, 0.72]
          : const [0.91, 0.86, 0.70];
      colors.addAll(List<double>.generate(3, (channel) {
        final land = lowland[channel] +
            (upland[channel] - lowland[channel]) * elevation;
        final exposed = (slope * 0.34).clamp(0.0, 0.34);
        final blended = land * (1.0 - exposed) +
            slopeTint[channel] * exposed;
        return (blended * variation).clamp(0.0, 1.0).toDouble();
      }));
      return index;
    }

    // Restore the proven #330 meadow footprint, but accelerate its river mask.
    // A small spatial hash narrows each river query to nearby route segments;
    // shared terrain vertices are classified once and reused by adjacent faces.
    const riverCellSize = 8.0;
    final riverClearance = kCelestialRiverHeadHalfWidth +
        kCelestialRiverKerbFootEdge + 2.5;
    final riverClearanceSquared = riverClearance * riverClearance;
    String riverCellKey(int x, int z) => '$x:$z';
    final riverSegmentsByCell = <String, List<int>>{};
    for (var segment = 0;
        segment < kCelestialRiverControlPoints.length - 1;
        segment++) {
      final a = kCelestialRiverControlPoints[segment];
      final b = kCelestialRiverControlPoints[segment + 1];
      final minX = ((min(a[0], b[0]) - riverClearance) / riverCellSize).floor();
      final maxX = ((max(a[0], b[0]) + riverClearance) / riverCellSize).floor();
      final minZ = ((min(a[1], b[1]) - riverClearance) / riverCellSize).floor();
      final maxZ = ((max(a[1], b[1]) + riverClearance) / riverCellSize).floor();
      for (var cellX = minX; cellX <= maxX; cellX++) {
        for (var cellZ = minZ; cellZ <= maxZ; cellZ++) {
          (riverSegmentsByCell[riverCellKey(cellX, cellZ)] ??= <int>[])
              .add(segment);
        }
      }
    }

    bool isExcludedPoint(double x, double z) {
      for (final lake in kNatureLakes) {
        final dx = x - lake[0], dz = z - lake[1];
        final radius = lake[3] + 2.5;
        if (dx * dx + dz * dz <= radius * radius) return true;
      }
      for (final mountain in kNatureMountains) {
        final dx = x - mountain[0], dz = z - mountain[1];
        final radius = mountain[2] + 2.5;
        if (dx * dx + dz * dz <= radius * radius) return true;
      }
      final px = (x - _kPlateauX) / (_kPlateauRadiusX + 2.0);
      final pz = (z - _kPlateauZ) / (_kPlateauRadiusZ + 2.0);
      if (px * px + pz * pz <= 1.0) return true;

      final candidates = riverSegmentsByCell[riverCellKey(
        (x / riverCellSize).floor(),
        (z / riverCellSize).floor(),
      )];
      if (candidates == null) return false;
      for (final segment in candidates) {
        final a = kCelestialRiverControlPoints[segment];
        final b = kCelestialRiverControlPoints[segment + 1];
        final dx = b[0] - a[0], dz = b[1] - a[1];
        final lengthSquared = dx * dx + dz * dz;
        final t = lengthSquared <= 1e-12
            ? 0.0
            : (((x - a[0]) * dx + (z - a[1]) * dz) / lengthSquared)
                .clamp(0.0, 1.0).toDouble();
        final ox = x - (a[0] + t * dx);
        final oz = z - (a[1] + t * dz);
        if (ox * ox + oz * oz < riverClearanceSquared) return true;
      }
      return false;
    }

    final vertexExcluded = List<bool>.filled(source.vertices.length, false);
    final vertexExclusionReady =
        List<bool>.filled(source.vertices.length, false);
    var exclusionVertexSamples = 0;
    bool isExcludedVertex(int index) {
      if (!vertexExclusionReady[index]) {
        final vertex = source.vertices[index];
        vertexExcluded[index] = isExcludedPoint(vertex.x, vertex.z);
        vertexExclusionReady[index] = true;
        exclusionVertexSamples++;
      }
      return vertexExcluded[index];
    }

    var maskedFaces = 0;
    final totalFaces = source.triangles.length;
    for (var faceIndex = 0; faceIndex < totalFaces; faceIndex++) {
      final face = source.triangles[faceIndex];
      final a = source.vertices[face.a];
      final b = source.vertices[face.b];
      final c = source.vertices[face.c];
      // Keep the exact #330 four-sample cutout rule. Only test the centroid
      // when all three memoized corners are already inside an exclusion.
      if (isExcludedVertex(face.a) &&
          isExcludedVertex(face.b) &&
          isExcludedVertex(face.c) &&
          isExcludedPoint(
            (a.x + b.x + c.x) / 3,
            (a.z + b.z + c.z) / 3,
          )) {
        maskedFaces++;
        continue;
      }
      indices
        ..add(appendVertex(face.a))
        ..add(appendVertex(face.b))
        ..add(appendVertex(face.c));
      if ((faceIndex & 1023) == 1023) {
        if ((faceIndex & 16383) == 16383) {
          _recordPrototypeDiagnostic(
            'TERRAIN MESH BUILD PROGRESS | faces=${faceIndex + 1}/$totalFaces '
            'vertices=${positions.length ~/ 3} masked=$maskedFaces '
            'cachedCornerTests=$exclusionVertexSamples '
            'riverSpatialCells=${riverSegmentsByCell.length} '
            'elapsedMs=${buildWatch.elapsedMilliseconds}',
          );
        }
        await Future<void>.delayed(Duration.zero);
        if (_disposed) throw StateError('terrain mesh build disposed');
      }
    }
    _recordPrototypeDiagnostic(
      'TERRAIN MESH MASK COMPLETE | faces=$totalFaces '
      'vertices=${positions.length ~/ 3} masked=$maskedFaces '
      'cachedCornerTests=$exclusionVertexSamples '
      'riverSpatialCells=${riverSegmentsByCell.length} '
      'elapsedMs=${buildWatch.elapsedMilliseconds}',
    );

    final geometry = three.BufferGeometry();
    ownedGeometries.add(geometry);
    geometry.setAttribute(
      'position',
      three.Float32BufferAttribute(Float32Array.from(positions), 3),
    );
    geometry.setAttribute(
      'color',
      three.Float32BufferAttribute(Float32Array.from(colors), 3),
    );
    geometry.setAttribute(
      'uv',
      three.Float32BufferAttribute(Float32Array.from(uvs), 2),
    );
    geometry.setIndex(indices);
    if (_mainIslandTerrainWorld.edits.undoCount == 0) {
      // Reuse the normals already computed by Terrain Core.
      final normals = <double>[];
      for (final v in source.vertices) {
        normals.addAll([v.normalX, v.normalY, v.normalZ]);
      }
      geometry.setAttribute(
        'normal',
        three.Float32BufferAttribute(Float32Array.from(normals), 3),
      );
    } else {
      geometry.computeVertexNormals();
    }
    geometry.computeBoundingBox();
    geometry.computeBoundingSphere();
    buildWatch.stop();
    _recordPrototypeDiagnostic('TERRAIN MESH BUILD COMPLETE | vertices=${positions.length ~/ 3} triangles=${indices.length ~/ 3} restoredEdits=${_mainIslandTerrainWorld.edits.undoCount} buildMs=${buildWatch.elapsedMilliseconds}');

    final material = three.MeshPhongMaterial({
      'vertexColors': true,
      'side': three.DoubleSide,
      'shininess': 7,
      'flatShading': false,
      'emissive': 0x101D0B,
    });
    _proceduralMeadowMaterial = material;
    final texture =
        _meadowTerrainTexture ??= createProceduralMeadowTexture();
    material.map = texture;
    final mesh = three.Mesh(geometry, material)
      ..name = 'jannati_procedural_terrain_core';
    _terrainMeadowMesh = mesh;
    final message =
        'TERRAIN CORE ACTIVE | vertices=${positions.length ~/ 3} '
        'triangles=${indices.length ~/ 3} masked=$maskedFaces '
        'maxEdge=${_mainIslandTerrainCore.maxEdgeLength.toStringAsFixed(1)} '
        'texture=procedural-meadow-256 '
        'surfaceColor=elevation+slope-biome '
        'coreBuildMs=${_mainIslandTerrainCore.constructionMilliseconds} '
        'renderDpr=${_dpr.toStringAsFixed(2)}';
    debugPrint(message);
    _recordPrototypeDiagnostic(message);
    return mesh;
  }

  /// Converts the authored path placements into material-compatible
  /// world-space batches. This preserves their sculpted footprint and UVs,
  /// while removing dozens of per-placement Mesh draw submissions.
  void _buildBatchedMainIslandPaths(
    three.Group parent,
    List<three.Mesh> sources,
    Set<three.BufferGeometry>? ownedGeometries,
  ) {
    final watch = Stopwatch()..start();
    parent.updateMatrixWorld(true);
    final batches = <({Object material, bool hasUv, bool hasColor}), ({
      dynamic material,
      List<double> positions,
      List<double> uvs,
      List<double> colors,
      List<int> indices,
    })>{};
    var sourceVertices = 0.0;
    var sourceTriangles = 0.0;
    var fallbackMeshes = 0;
    final disposedSources = <three.BufferGeometry>{};

    for (final mesh in sources) {
      final geometry = mesh.geometry;
      final position = geometry?.getAttribute('position');
      if (geometry == null || position == null || position.count < 3 ||
          mesh.material == null || mesh.material is List) {
        // Preserve unusual/multi-material meshes rather than flattening their
        // material groups incorrectly.
        mesh.updateMatrixWorld(true);
        mesh.matrix.copy(mesh.matrixWorld);
        mesh.matrixAutoUpdate = false;
        parent.add(mesh);
        _groundSurfaceMeshes.add((
          mesh: mesh,
          kind: MainIslandGroundKind.path,
        ));
        fallbackMeshes++;
        continue;
      }
      mesh.updateMatrixWorld(true);
      final world = mesh.matrixWorld.elements;
      final uv = geometry.getAttribute('uv');
      final color = geometry.getAttribute('color');
      final key = (
        material: mesh.material as Object,
        hasUv: uv != null,
        hasColor: color != null,
      );
      final batch = batches.putIfAbsent(
        key,
        () => (
          material: mesh.material,
          positions: <double>[],
          uvs: <double>[],
          colors: <double>[],
          indices: <int>[],
        ),
      );
      final baseVertex = batch.positions.length ~/ 3;
      sourceVertices += position.count.toInt();
      for (var vertex = 0; vertex < position.count; vertex++) {
        final x = position.getX(vertex).toDouble();
        final y = position.getY(vertex).toDouble();
        final z = position.getZ(vertex).toDouble();
        batch.positions.addAll([
          (world[0] * x + world[4] * y + world[8] * z + world[12]).toDouble(),
          (world[1] * x + world[5] * y + world[9] * z + world[13]).toDouble(),
          (world[2] * x + world[6] * y + world[10] * z + world[14]).toDouble(),
        ]);
        if (uv != null) {
          batch.uvs.addAll([
            uv.getX(vertex).toDouble(),
            uv.getY(vertex).toDouble(),
          ]);
        }
        if (color != null) {
          batch.colors.addAll([
            color.getX(vertex).toDouble(),
            color.getY(vertex).toDouble(),
            color.itemSize > 2 ? color.getZ(vertex).toDouble() : 0.0,
          ]);
        }
      }
      final index = geometry.index;
      final elementCount = index == null ? position.count : index.count;
      sourceTriangles += elementCount.toInt() ~/ 3;
      if (index == null) {
        for (var vertex = 0; vertex < position.count; vertex++) {
          batch.indices.add(baseVertex + vertex);
        }
      } else {
        for (var offset = 0; offset < index.count; offset++) {
          batch.indices.add(baseVertex + index.getX(offset)!.toInt());
        }
      }
      if (disposedSources.add(geometry)) {
        ownedGeometries?.remove(geometry);
        geometry.dispose();
      }
    }

    var outputMeshes = 0;
    var outputVertices = 0;
    var outputTriangles = 0;
    for (final batch in batches.values) {
      if (batch.indices.isEmpty) continue;
      final geometry = three.BufferGeometry()
        ..setAttribute(
          'position',
          three.Float32BufferAttribute(
            Float32Array.from(batch.positions),
            3,
          ),
        );
      if (batch.uvs.isNotEmpty) {
        geometry.setAttribute(
          'uv',
          three.Float32BufferAttribute(Float32Array.from(batch.uvs), 2),
        );
      }
      if (batch.colors.isNotEmpty) {
        geometry.setAttribute(
          'color',
          three.Float32BufferAttribute(Float32Array.from(batch.colors), 3),
        );
      }
      geometry
        ..setIndex(batch.indices)
        ..computeVertexNormals()
        ..computeBoundingBox()
        ..computeBoundingSphere();
      ownedGeometries?.add(geometry);
      final merged = three.Mesh(geometry, batch.material)
        ..name = 'jannati_batched_procedural_path';
      parent.add(merged);
      _groundSurfaceMeshes.add((
        mesh: merged,
        kind: MainIslandGroundKind.path,
      ));
      outputMeshes++;
      outputVertices += batch.positions.length ~/ 3;
      outputTriangles += batch.indices.length ~/ 3;
    }
    watch.stop();
    final diagnostic =
        'PATH BATCH | sourceMeshes=${sources.length} '
        'sourceVertices=$sourceVertices sourceTriangles=$sourceTriangles '
        'outputMeshes=$outputMeshes outputVertices=$outputVertices '
        'outputTriangles=$outputTriangles fallbackMeshes=$fallbackMeshes '
        'buildMs=${watch.elapsedMilliseconds}';
    debugPrint(diagnostic);
    _recordPrototypeDiagnostic(diagnostic);
  }

  /// Builds a narrow, continuous shoulder from the true outer boundary of
  /// the imported path surface. Shared interior triangle edges are cancelled,
  /// so the shoulder follows the complete path rather than each GLB triangle.
  Future<void> _buildMainIslandPathShoulders(
    three.Group parent,
    Set<three.BufferGeometry> ownedGeometries,
  ) async {
    parent.updateMatrixWorld(true);
    final edgeCounts = <(int, int), int>{};
    final edgeData = <(int, int), List<double>>{};
    final seenTriangles = <(int, int, int)>{};
    var sourceMeshes = 0;
    var sourceTriangles = 0;
    var walkableTriangles = 0;
    var rejectedShortOrLongEdges = 0;
    var rejectedByMask = 0;
    var rejectedByTerrain = 0;

    int vertexKey(double x, double z) {
      final qx = (x * 1000).round();
      final qz = (z * 1000).round();
      return (qx.toUnsigned(32) << 32) | qz.toUnsigned(32);
    }
    (int, int) edgeKey(int a, int b) => a <= b ? (a, b) : (b, a);

    void addEdge(
      three.Vector3 a,
      three.Vector3 b,
      double centerX,
      double centerZ,
    ) {
      final ka = vertexKey(a.x, a.z), kb = vertexKey(b.x, b.z);
      if (ka == kb) return;
      final key = edgeKey(ka, kb);
      edgeCounts.update(key, (value) => value + 1, ifAbsent: () => 1);
      edgeData.putIfAbsent(key, () => [
        a.x, a.y, a.z, b.x, b.y, b.z, centerX, centerZ,
      ]);
    }

    for (final source in _groundSurfaceMeshes) {
      if (source.kind != MainIslandGroundKind.path) continue;
      sourceMeshes++;
      final mesh = source.mesh;
      final geometry = mesh.geometry;
      if (geometry == null) continue;
      final position = geometry.getAttribute('position');
      if (position == null || position.count < 3) continue;
      mesh.updateMatrixWorld(true);
      final e = mesh.matrixWorld.elements;
      three.Vector3 worldVertex(int index) {
        final x = position.getX(index), y = position.getY(index);
        final z = position.getZ(index);
        return three.Vector3(
          e[0] * x + e[4] * y + e[8] * z + e[12],
          e[1] * x + e[5] * y + e[9] * z + e[13],
          e[2] * x + e[6] * y + e[10] * z + e[14],
        );
      }

      final index = geometry.index;
      final count = index == null ? position.count : index.count;
      for (var offset = 0; offset + 2 < count; offset += 3) {
        sourceTriangles++;
        if ((offset & 6143) == 6141) {
          await Future<void>.delayed(Duration.zero);
          if (_disposed) return;
        }
        final ia = index == null ? offset : index.getX(offset)!.toInt();
        final ib = index == null ? offset + 1 : index.getX(offset + 1)!.toInt();
        final ic = index == null ? offset + 2 : index.getX(offset + 2)!.toInt();
        final a = worldVertex(ia), b = worldVertex(ib), c = worldVertex(ic);
        final abX = b.x - a.x, abY = b.y - a.y, abZ = b.z - a.z;
        final acX = c.x - a.x, acY = c.y - a.y, acZ = c.z - a.z;
        final nx = abY * acZ - abZ * acY;
        final ny = abZ * acX - abX * acZ;
        final nz = abX * acY - abY * acX;
        final normalLength = sqrt(nx * nx + ny * ny + nz * nz);
        if (!normalLength.isFinite || normalLength < 1e-8 ||
            ny.abs() / normalLength < 0.35) {
          continue;
        }
        final keys = [vertexKey(a.x, a.z), vertexKey(b.x, b.z),
          vertexKey(c.x, c.z)]..sort();
        if (!seenTriangles.add((keys[0], keys[1], keys[2]))) continue;
        walkableTriangles++;
        final centerX = (a.x + b.x + c.x) / 3;
        final centerZ = (a.z + b.z + c.z) / 3;
        addEdge(a, b, centerX, centerZ);
        addEdge(b, c, centerX, centerZ);
        addEdge(c, a, centerX, centerZ);
      }
    }

    final positions = <double>[];
    final colors = <double>[];
    final indices = <int>[];
    var boundarySegments = 0;

    void appendVertex(double x, double y, double z, int band) {
      positions.addAll([x, y, z]);
      if (band == 0) {
        colors.addAll([0.43, 0.37, 0.28]);
      } else if (band == 1) {
        colors.addAll([0.48, 0.45, 0.33]);
      } else {
        colors.addAll([0.36, 0.46, 0.25]);
      }
    }

    var processedEdges = 0;
    for (final entry in edgeCounts.entries) {
      processedEdges++;
      if ((processedEdges & 2047) == 0) {
        await Future<void>.delayed(Duration.zero);
        if (_disposed) return;
      }
      if (entry.value != 1) continue;
      final data = edgeData[entry.key]!;
      final ax = data[0], ay = data[1], az = data[2];
      final bx = data[3], by = data[4], bz = data[5];
      final cx = data[6], cz = data[7];
      final dx = bx - ax, dz = bz - az;
      final edgeLength = sqrt(dx * dx + dz * dz);
      if (edgeLength < 0.22 || edgeLength > 4.25) {
        rejectedShortOrLongEdges++;
        continue;
      }

      final midX = (ax + bx) * 0.5, midZ = (az + bz) * 0.5;
      var outX = midX - cx, outZ = midZ - cz;
      final outLength = sqrt(outX * outX + outZ * outZ);
      if (outLength < 1e-6) continue;
      outX /= outLength;
      outZ /= outLength;

      const shoulderWidth = 0.62;
      final outerAX = ax + outX * shoulderWidth;
      final outerAZ = az + outZ * shoulderWidth;
      final outerBX = bx + outX * shoulderWidth;
      final outerBZ = bz + outZ * shoulderWidth;
      final sampleA = _mainIslandSurfaceHeightAt(outerAX, outerAZ);
      final sampleB = _mainIslandSurfaceHeightAt(outerBX, outerBZ);
      if (_isProceduralMeadowPointFast(outerAX, outerAZ) ||
          _isProceduralMeadowPointFast(outerBX, outerBZ)) {
        rejectedByMask++;
        continue;
      }
      // The path may run along the island perimeter where the terrain-core
      // sampler intentionally returns null. Keep the shoulder continuous by
      // falling back to the already-sculpted path edge height there.
      final outerAY = sampleA ?? ay;
      final outerBY = sampleB ?? by;
      if (!outerAY.isFinite || !outerBY.isFinite) {
        rejectedByTerrain++;
        continue;
      }

      final base = positions.length ~/ 3;
      final midAX = ax + outX * 0.27, midAZ = az + outZ * 0.27;
      final midBX = bx + outX * 0.27, midBZ = bz + outZ * 0.27;
      final midAY = ay * 0.62 + outerAY * 0.38 - 0.012;
      final midBY = by * 0.62 + outerBY * 0.38 - 0.012;
      appendVertex(ax, ay + 0.006, az, 0);
      appendVertex(midAX, midAY, midAZ, 1);
      appendVertex(outerAX, outerAY + 0.012, outerAZ, 2);
      appendVertex(bx, by + 0.006, bz, 0);
      appendVertex(midBX, midBY, midBZ, 1);
      appendVertex(outerBX, outerBY + 0.012, outerBZ, 2);
      indices.addAll([
        base, base + 1, base + 3,
        base + 1, base + 4, base + 3,
        base + 1, base + 2, base + 4,
        base + 2, base + 5, base + 4,
      ]);
      boundarySegments++;
    }

    if (indices.isEmpty) {
      debugPrint(
        'PATH SHOULDER EMPTY | meshes=$sourceMeshes triangles=$sourceTriangles '
        'walkable=$walkableTriangles boundary=${edgeCounts.values.where((count) => count == 1).length} '
        'edgeRejected=$rejectedShortOrLongEdges maskRejected=$rejectedByMask '
        'terrainRejected=$rejectedByTerrain',
      );
      return;
    }
    final geometry = three.BufferGeometry();
    ownedGeometries.add(geometry);
    geometry.setAttribute(
      'position',
      three.Float32BufferAttribute(Float32Array.from(positions), 3),
    );
    geometry.setAttribute(
      'color',
      three.Float32BufferAttribute(Float32Array.from(colors), 3),
    );
    geometry.setIndex(indices);
    geometry.computeVertexNormals();
    final material = _pathShoulderMaterial ??= three.MeshPhongMaterial({
      'name': 'JANNATI_Path_Shoulder_Transition',
      'color': 0xffffff,
      'vertexColors': true,
      'side': three.DoubleSide,
      'shininess': 3,
      'specular': 0x17130e,
    });
    final shoulder = three.Mesh(geometry, material)
      ..name = 'jannati_path_shoulders';
    parent.add(shoulder);
    _groundSurfaceMeshes.add((
      mesh: shoulder,
      kind: MainIslandGroundKind.path,
    ));
    debugPrint(
      'PATH SHOULDER | boundarySegments=$boundarySegments '
      'triangles=${indices.length ~/ 3} width=0.62 '
      'meshes=$sourceMeshes sourceTriangles=$sourceTriangles '
      'walkable=$walkableTriangles edgeRejected=$rejectedShortOrLongEdges '
      'maskRejected=$rejectedByMask terrainRejected=$rejectedByTerrain',
    );
  }

  /// Height-only production query for geometry alignment. With no user edits,
  /// use TerrainCore's indexed height query (no normal/biome work); after an
  /// edit, resolve against the shared editable surface.
  double? _mainIslandSurfaceHeightAt(double x, double z) {
    if (_mainIslandTerrainWorld.edits.undoCount == 0) {
      return _mainIslandTerrainCore.heightOnMeshAt(x, z);
    }
    return _mainIslandTerrainWorld.sampleAt(x, z)?.height;
  }

  /// Builds the visible meadow from one connected Terrain Core mesh.
  /// Legacy meadow GLB tiles are not loaded; the authored path remains a
  /// separate overlay so its distinct material and walkability are preserved.

  void _restoreTerrainWorld() {
    if (_terrainWorldRestored) return;
    _terrainWorldRestored = true;
    try {
      final saved = _storage.getTerrainWorldJson();
      if (saved == null || saved.isEmpty) {
        _recordPrototypeDiagnostic(
          'TERRAIN WORLD RESTORE EMPTY | storageKey=jannati_terrain_world_v1',
        );
        return;
      }
      _recordPrototypeDiagnostic(
        'TERRAIN WORLD RESTORE DATA FOUND | bytes=${utf8.encode(saved).length}',
      );
      final decoded = jsonDecode(saved);
      if (decoded is Map) {
        _mainIslandTerrainWorld.restoreFromJson(Map<String, dynamic>.from(decoded));
        _recordPrototypeDiagnostic('TERRAIN WORLD RESTORED | edits=${_mainIslandTerrainWorld.edits.undoCount} basins=${_mainIslandTerrainWorld.basins.length}');
      }
    } catch (error) {
      debugPrint('⚠️ terrain world restore failed: $error');
      _recordPrototypeDiagnostic('TERRAIN WORLD RESTORE FAILED | $error');
    }
  }

  void _persistTerrainWorld() {
    try { unawaited(_storage.saveTerrainWorldJson(jsonEncode(_mainIslandTerrainWorld.toJson()))); }
    catch (error) { debugPrint('⚠️ terrain world save failed: $error'); }
  }

  void _rebuildTerrainWaterMeshes(three.Group parent) {
    for (final mesh in _terrainWaterMeshes) {
      parent.remove(mesh);
      mesh.geometry?.dispose();
    }
    _terrainWaterMeshes.clear();
    _terrainWaterMaterial ??= three.MeshPhongMaterial({
      'name': 'JANNATI_EDITABLE_TERRAIN_WATER',
      'color': 0x35BBD0, 'emissive': 0x062D38, 'transparent': true,
      'opacity': 0.86, 'shininess': 92, 'specular': 0xB7F6FF,
      'side': three.DoubleSide,
    });
    for (final basin in _mainIslandTerrainWorld.basins) {
      final water = three.Mesh(
        three.CircleGeometry(radius: basin.radius, segments: 56),
        _terrainWaterMaterial!,
      )
        ..name = 'jannati_editable_basin_${basin.id}'
        ..rotation.x = -three.Math.pi / 2;
      water.position.set(basin.x, basin.waterLevel + 0.025, basin.z);
      parent.add(water);
      _terrainWaterMeshes.add(water);
    }
  }

  void _refreshTerrainSurface() {
    final edits = _mainIslandTerrainWorld.edits;
    final meadow = _terrainMeadowMesh;
    final meadowGeometry = meadow?.geometry;
    if (meadow != null && meadowGeometry != null) {
      final source = meadowGeometry.getAttribute('position');
      if (source != null) {
        final positions = <double>[];
        for (var i = 0; i < source.count; i++) {
          final x = source.getX(i), z = source.getZ(i);
          positions.addAll([x, edits.heightAt(x, z), z]);
        }
        meadowGeometry.setAttribute('position', three.Float32BufferAttribute(Float32Array.from(positions), 3));
        meadowGeometry.computeVertexNormals();
        meadowGeometry.computeBoundingBox();
        meadowGeometry.computeBoundingSphere();
      }
    }
    for (final entry in _groundSurfaceMeshes) {
      if (entry.kind != MainIslandGroundKind.path || identical(entry.mesh, meadow)) continue;
      final geometry = entry.mesh.geometry;
      final source = geometry?.getAttribute('position');
      if (geometry == null || source == null) continue;
      final positions = <double>[];
      for (var i = 0; i < source.count; i++) {
        final x = source.getX(i), z = source.getZ(i), oldY = source.getY(i);
        final baseY = _mainIslandTerrainCore.heightOnMeshAt(x, z);
        positions.addAll([x, baseY == null ? oldY : edits.heightAt(x, z) + oldY - baseY, z]);
      }
      geometry.setAttribute('position', three.Float32BufferAttribute(Float32Array.from(positions), 3));
      geometry.computeVertexNormals();
      geometry.computeBoundingBox();
      geometry.computeBoundingSphere();
    }
    final shell = _terrainShellMesh;
    final parent = _terrainParent;
    if (shell != null && parent != null) {
      final data = JannatiTerrainShell.build(_mainIslandTerrainCore, edits: edits, depth: 15.0);
      final geometry = three.BufferGeometry()
        ..setAttribute('position', three.Float32BufferAttribute(Float32Array.from(data.positions), 3))
        ..setAttribute('color', three.Float32BufferAttribute(Float32Array.from(data.colors), 3))
        ..setIndex(data.indices)
        ..computeVertexNormals()
        ..computeBoundingBox()
        ..computeBoundingSphere();
      final previous = shell.geometry;
      shell.geometry = geometry;
      previous?.dispose();
      final owned = _groundOwnedGeometries[parent];
      if (owned != null) {
        if (previous != null) owned.remove(previous);
        owned.add(geometry);
      }
    }
    for (final cover in _groundCoverObjects) {
      final object = cover.object;
      final sample = edits.sampleAt(object.position.x, object.position.z);
      if (sample == null) continue;
      object.position.y = sample.height + cover.offset;
      object.rotation.x = atan2(sample.normalZ, sample.normalY);
      object.rotation.z = -atan2(sample.normalX, sample.normalY);
    }
    _recordPrototypeDiagnostic('TERRAIN EDIT COMMIT | mode=${_terrainWaterMode ? "water" : _terrainBrushMode.name} vertices=${meadowGeometry?.getAttribute('position')?.count ?? 0} edits=${edits.undoCount} basins=${_mainIslandTerrainWorld.basins.length}');
    _persistTerrainWorld();
  }

  List<double>? _terrainPointAt(Offset local) {
    final mesh = _terrainMeadowMesh;
    if (mesh == null || _width <= 0 || _height <= 0) return null;
    mesh.updateMatrixWorld(true);
    final ray = three.Raycaster();
    ray.setFromCamera(three.Vector2((local.dx / _width) * 2 - 1, -(local.dy / _height) * 2 + 1), _camera);
    final hits = ray.intersectObjects([mesh], false);
    if (hits.isEmpty) return null;
    final point = hits.first.point;
    return <double>[point.x, point.z];
  }

  void _appendTerrainStrokePoint(Offset local) {
    final point = _terrainPointAt(local);
    if (point == null) return;
    if (_terrainStrokePoints.isNotEmpty) {
      final previous = _terrainStrokePoints.last;
      final dx = point[0] - previous[0], dz = point[1] - previous[1];
      if (dx * dx + dz * dz < 0.36) return;
    }
    _terrainStrokePoints.add(point);
  }

  void _finishTerrainStroke() {
    if (!_terrainPointerActive || _terrainStrokePoints.isEmpty || _terrainEditorBusy) {
      _terrainPointerActive = false; _terrainStrokePoints.clear(); return;
    }
    _terrainEditorBusy = true;
    try {
      if (_terrainWaterMode) {
        final center = _terrainStrokePoints.first;
        final sample = _mainIslandTerrainWorld.sampleAt(center[0], center[1]);
        if (sample != null) {
          _mainIslandTerrainWorld.carveBasin(
            id: DateTime.now().microsecondsSinceEpoch.toString(),
            x: center[0], z: center[1],
            radius: _terrainBrushRadius * 0.82,
            shoreWidth: _terrainBrushRadius * 0.38,
            waterLevel: sample.height - 0.12, depth: 1.45,
          );
        }
        if (_terrainParent != null) _rebuildTerrainWaterMeshes(_terrainParent!);
      } else {
        _mainIslandTerrainWorld.applyStroke(
          mode: _terrainBrushMode,
          points: List<List<double>>.from(_terrainStrokePoints),
          radius: _terrainBrushRadius,
          strength: _terrainBrushStrength,
          targetHeight: _terrainFlattenTarget,
        );
      }
      _refreshTerrainSurface();
    } catch (error) {
      debugPrint('⚠️ terrain stroke failed: $error');
      _recordPrototypeDiagnostic('TERRAIN EDIT FAILED | $error');
    } finally {
      _terrainPointerActive = false; _terrainStrokePoints.clear();
      _terrainEditorBusy = false;
      if (mounted) setState(() {});
    }
  }

  void _undoTerrainEdit() {
    if (!_mainIslandTerrainWorld.undo()) return;
    if (_terrainParent != null) _rebuildTerrainWaterMeshes(_terrainParent!);
    _refreshTerrainSurface();
    if (mounted) setState(() {});
  }

  void _redoTerrainEdit() {
    if (!_mainIslandTerrainWorld.redo()) return;
    if (_terrainParent != null) _rebuildTerrainWaterMeshes(_terrainParent!);
    _refreshTerrainSurface();
    if (mounted) setState(() {});
  }

  Widget _buildTerrainEditorPanel() {
    Widget tool(String label, IconData icon, bool selected, VoidCallback select) => ChoiceChip(
      selected: selected,
      onSelected: (_) => setState(() { _terrainWaterMode = false; select(); }),
      label: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 15), const SizedBox(width: 4), Text(label, style: const TextStyle(fontSize: 11)),
      ]),
      selectedColor: const Color(0xFFB7D66B),
      backgroundColor: const Color(0xFF143B28),
      labelStyle: TextStyle(color: selected ? const Color(0xFF102719) : Colors.white, fontWeight: FontWeight.w600),
      side: BorderSide(color: const Color(0xFFFFD700).withValues(alpha: 0.24)),
      visualDensity: VisualDensity.compact,
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 9),
      decoration: BoxDecoration(
        color: const Color(0xF20A2118), borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFB7D66B).withValues(alpha: 0.45)),
      ),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Icon(Icons.terrain, color: Color(0xFFFFD700), size: 17), const SizedBox(width: 6),
            const Expanded(child: Text('تشكيل الأرض · اسحب على سطح المرج', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold))),
            IconButton(
              visualDensity: VisualDensity.compact, constraints: const BoxConstraints.tightFor(width: 30, height: 30),
              padding: EdgeInsets.zero, tooltip: 'إغلاق أدوات الأرض',
              onPressed: () => setState(() { _terrainEditMode = false; _terrainPointerActive = false; _terrainStrokePoints.clear(); _controls.enabled = true; }),
              icon: const Icon(Icons.close, color: Colors.white70, size: 17),
            ),
          ]),
          Wrap(spacing: 5, runSpacing: 2, children: [
            tool('رفع', Icons.add, !_terrainWaterMode && _terrainBrushMode == JannatiTerrainEditMode.raise, () => _terrainBrushMode = JannatiTerrainEditMode.raise),
            tool('خفض', Icons.remove, !_terrainWaterMode && _terrainBrushMode == JannatiTerrainEditMode.lower, () => _terrainBrushMode = JannatiTerrainEditMode.lower),
            tool('تسوية', Icons.horizontal_rule, !_terrainWaterMode && _terrainBrushMode == JannatiTerrainEditMode.flatten, () => _terrainBrushMode = JannatiTerrainEditMode.flatten),
            tool('تنعيم', Icons.blur_on, !_terrainWaterMode && _terrainBrushMode == JannatiTerrainEditMode.smooth, () => _terrainBrushMode = JannatiTerrainEditMode.smooth),
            ChoiceChip(
              selected: _terrainWaterMode, onSelected: (v) => setState(() => _terrainWaterMode = v),
              label: const Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.water, size: 15), SizedBox(width: 4), Text('بحيرة / بحر', style: TextStyle(fontSize: 11))]),
              selectedColor: const Color(0xFF7DE3E8), backgroundColor: const Color(0xFF143B28),
              labelStyle: TextStyle(color: _terrainWaterMode ? const Color(0xFF08252B) : Colors.white),
              visualDensity: VisualDensity.compact,
            ),
          ]),
          Row(children: [
            const SizedBox(width: 48, child: Text('الحجم', style: TextStyle(color: Colors.white70, fontSize: 10))),
            Expanded(child: Slider(value: _terrainBrushRadius, min: 3, max: 24, divisions: 21, activeColor: const Color(0xFFB7D66B), onChanged: (v) => setState(() => _terrainBrushRadius = v))),
            SizedBox(width: 30, child: Text(_terrainBrushRadius.toStringAsFixed(0), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 10))),
          ]),
          Row(children: [
            const SizedBox(width: 48, child: Text('القوة', style: TextStyle(color: Colors.white70, fontSize: 10))),
            Expanded(child: Slider(value: _terrainBrushStrength, min: 0.1, max: 1, divisions: 9, activeColor: const Color(0xFFB7D66B), onChanged: (v) => setState(() => _terrainBrushStrength = v))),
            SizedBox(width: 30, child: Text(_terrainBrushStrength.toStringAsFixed(1), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 10))),
          ]),
          Row(children: [
            Text('تعديلات: ${_mainIslandTerrainWorld.edits.undoCount}', style: const TextStyle(color: Colors.white60, fontSize: 10)),
            const Spacer(),
            TextButton.icon(onPressed: _mainIslandTerrainWorld.edits.canUndo ? _undoTerrainEdit : null, icon: const Icon(Icons.undo, size: 14), label: const Text('تراجع', style: TextStyle(fontSize: 10))),
            TextButton.icon(onPressed: _mainIslandTerrainWorld.edits.canRedo ? _redoTerrainEdit : null, icon: const Icon(Icons.redo, size: 14), label: const Text('إعادة', style: TextStyle(fontSize: 10))),
          ]),
        ]),
      ),
    );
  }

  Future<void> _buildMainIslandGround(three.Group parent) async {
    _terrainParent = parent;
    _restoreTerrainWorld();
    final ownedGeometries = <three.BufferGeometry>{};
    _groundOwnedGeometries[parent] = ownedGeometries;
    _groundCoverageStatus = 'GROUND: path sculpt';
    await _buildNatureIsland(
      parent,
      groundOnly: true,
      deferGroundReconcile: true,
      ownedGroundGeometries: ownedGeometries,
    );
    if (_disposed) return;

    _groundCoverageStatus = 'GROUND: terrain mesh';
    final meadow = await _buildProceduralMeadowMesh(ownedGeometries);
    parent.add(meadow);
    _groundSurfaceMeshes.add((
      mesh: meadow,
      kind: MainIslandGroundKind.meadow,
    ));

    // The visible top and the island's underside now share the same Terrain
    // Core boundary and height source. This replaces the missing/disconnected
    // legacy edge with one continuous, tapered production shell.
    _groundCoverageStatus = 'GROUND: terrain shell';
    final shellData = JannatiTerrainShell.build(
      _mainIslandTerrainCore,
      edits: _mainIslandTerrainWorld.edits,
      depth: 15.0,
    );
    final shellGeometry = three.BufferGeometry()
      ..setAttribute(
        'position',
        three.Float32BufferAttribute(Float32Array.from(shellData.positions), 3),
      )
      ..setAttribute(
        'color',
        three.Float32BufferAttribute(Float32Array.from(shellData.colors), 3),
      )
      ..setIndex(shellData.indices)
      ..computeVertexNormals()
      ..computeBoundingBox()
      ..computeBoundingSphere();
    ownedGeometries.add(shellGeometry);
    final shellMaterial = three.MeshPhongMaterial({
      'name': 'JANNATI_Terrain_Core_Island_Shell',
      'vertexColors': true,
      'side': three.DoubleSide,
      'shininess': 4,
      'specular': 0x17130e,
    });
    final shell = three.Mesh(shellGeometry, shellMaterial)
      ..name = 'jannati_terrain_core_island_shell';
    parent.add(shell);
    _terrainShellMesh = shell;
    _rebuildTerrainWaterMeshes(parent);
    _recordPrototypeDiagnostic(
      'ISLAND ROCK SHELL | rings=${shellData.ringCount} '
      'boundary=${shellData.boundaryCount} '
      'bottomCapTriangles=${shellData.bottomCapTriangleCount} '
      'capExpected=${shellData.boundaryCount - 2} '
      'capComplete=${shellData.bottomCapTriangleCount == shellData.boundaryCount - 2} '
      'depth=15.0 closed=true material=layered-procedural-rock',
    );

    _groundCoverageStatus = 'GROUND: path transition';
    await _buildMainIslandPathShoulders(parent, ownedGeometries);
    final pathSources = _groundSurfaceMeshes
        .where((source) => source.kind == MainIslandGroundKind.path)
        .length;
    final message =
        'CONTINUOUS TERRAIN ACTIVE | meadowSource=single-terrain-core-mesh '
        'legacyMeadowGLB=disabled pathOverlayMeshes=$pathSources '
        'vertices=${_mainIslandTerrainCore.mesh.vertexCount} '
        'triangles=${_mainIslandTerrainCore.mesh.triangleCount} '
        'maxEdge=${_mainIslandTerrainCore.maxEdgeLength.toStringAsFixed(1)} '
        'surface=procedural-meadow+coast-upland-slope-palette '
        'relief=broad:1.15 medium:0.32 fine:0.04 coast:0.68/10.5';
    debugPrint(message);
    _recordPrototypeDiagnostic(message);

    _groundCoverageStatus = 'GROUND: surface index';
    await _captureMainIslandGroundSurface();
    if (_disposed || _groundSurface == null) return;
    _groundCoverageStatus = 'GROUND ready';
    _buildMeadowFlora();
  }

  // ignore: unused_element
  void _buildGroundMicroRelief(
    three.Group parent, {
    required Set<three.BufferGeometry> ownedGeometries,
  }) {
    final profile = kMainGroundDetailProfile;
    final surface = _groundSurface;
    if (surface == null) return;
    final rng = Random(0x4A414E);
    final positions = <double>[], colors = <double>[];
    final indices = <int>[];
    var placed = 0, attempts = 0;
    const sides = 7;
    while (placed < profile.patchCount && attempts < profile.patchCount * 90) {
      attempts++;
      final x = _kPlantMinX + rng.nextDouble() * (_kPlantMaxX - _kPlantMinX);
      final z = _kPlantMinZ + rng.nextDouble() * (_kPlantMaxZ - _kPlantMinZ);
      if (!_isPlantable(x, z)) continue;
      final courtX = (x - _kPlateauX) / _kPavingRadiusX;
      final courtZ = (z - _kPlateauZ) / _kPavingRadiusZ;
      if (courtX * courtX + courtZ * courtZ < 1.8) continue;
      final radius = profile.minimumRadius + rng.nextDouble() *
          (profile.maximumRadius - profile.minimumRadius);
      final angle = rng.nextDouble() * pi * 2, ca = cos(angle), sa = sin(angle);
      final baseIndex = positions.length ~/ 3;
      final baseSample = surface.sampleAt(x, z);
      if (baseSample == null || baseSample.kind != MainIslandGroundKind.meadow) continue;
      final baseY = baseSample.height;
      final colorHex = profile.palette[rng.nextInt(profile.palette.length)];
      final red = ((colorHex >> 16) & 0xFF) / 255.0;
      final green = ((colorHex >> 8) & 0xFF) / 255.0;
      final blue = (colorHex & 0xFF) / 255.0;
      positions.addAll([x, baseY + 0.025, z]);
      colors.addAll([red, green, blue]);
      var valid = true;
      final ring = <(double, double, double)>[];
      for (var side = 0; side < sides; side++) {
        final theta = side / sides * pi * 2;
        final wobble = 0.78 + rng.nextDouble() * 0.34;
        final localX = cos(theta) * radius * profile.elongation * wobble;
        final localZ = sin(theta) * radius / sqrt(profile.elongation) * wobble;
        final px = x + localX * ca - localZ * sa;
        final pz = z + localX * sa + localZ * ca;
        final ringSample = surface.sampleAt(px, pz);
        if (ringSample == null || ringSample.kind != MainIslandGroundKind.meadow) {
          valid = false;
          break;
        }
        ring.add((px, ringSample.height + 0.025 + sin(theta * 2 + angle) * profile.relief, pz));
      }
      if (!valid) {
        positions.removeRange(positions.length - 3, positions.length);
        colors.removeRange(colors.length - 3, colors.length);
        continue;
      }
      for (final vertex in ring) {
        positions.addAll([vertex.$1, vertex.$2, vertex.$3]);
        final shade = 0.88 + rng.nextDouble() * 0.22;
        colors.addAll([(red * shade).clamp(0.0, 1.0),
          (green * shade).clamp(0.0, 1.0), (blue * shade).clamp(0.0, 1.0)]);
      }
      for (var side = 0; side < sides; side++) {
        indices.addAll([baseIndex, baseIndex + 1 + side,
          baseIndex + 1 + (side + 1) % sides]);
      }
      placed++;
    }
    if (indices.isEmpty) return;
    final geometry = three.BufferGeometry();
    ownedGeometries.add(geometry);
    geometry.setAttribute('position', three.Float32BufferAttribute(Float32Array.from(positions), 3));
    geometry.setAttribute('color', three.Float32BufferAttribute(Float32Array.from(colors), 3));
    geometry.setIndex(indices);
    geometry.computeVertexNormals();
    final material = three.MeshPhongMaterial({
      'vertexColors': true, 'side': three.DoubleSide,
      'shininess': 3, 'flatShading': true,
    });
    parent.add(three.Mesh(geometry, material)..name = 'main_ground_micro_relief');
    debugPrint('ground relief | patches=$placed triangles=${indices.length ~/ 3} vertices=${positions.length ~/ 3}');
  }

  /// Builds a lightweight spatial index from the actual transformed meadow
  /// and path triangles. This is the runtime source of truth for ground Y.
  Future<void> _captureMainIslandGroundSurface({bool reconcileObjects = true}) async {
    final triangles = <MainIslandGroundTriangle>[];
    double? groundMinX, groundMaxX, groundMinY, groundMaxY, groundMinZ, groundMaxZ;
    var sourceVertexVisits = 0;
    var sourceTriangleCount = 0;
    void includeWorldVertex(three.Vector3 point) {
      groundMinX = groundMinX == null || point.x < groundMinX! ? point.x : groundMinX;
      groundMaxX = groundMaxX == null || point.x > groundMaxX! ? point.x : groundMaxX;
      groundMinY = groundMinY == null || point.y < groundMinY! ? point.y : groundMinY;
      groundMaxY = groundMaxY == null || point.y > groundMaxY! ? point.y : groundMaxY;
      groundMinZ = groundMinZ == null || point.z < groundMinZ! ? point.z : groundMinZ;
      groundMaxZ = groundMaxZ == null || point.z > groundMaxZ! ? point.z : groundMaxZ;
    }
    for (final source in _groundSurfaceMeshes) {
      // Terrain Core is the single height/walkability authority. The authored
      // path and shoulders are visual overlays already draped over that mesh;
      // indexing their dense triangles duplicated a large amount of work.
      if (source.kind == MainIslandGroundKind.path) continue;
      final mesh = source.mesh;
      final geometry = mesh.geometry;
      if (geometry == null) continue;
      final position = geometry.getAttribute('position');
      if (position == null || position.count < 3) continue;
      mesh.updateMatrixWorld(true);
      final e = mesh.matrixWorld.elements;
      three.Vector3 worldVertex(int index) {
        final x = position.getX(index);
        final y = position.getY(index);
        final z = position.getZ(index);
        return three.Vector3(
          e[0] * x + e[4] * y + e[8] * z + e[12],
          e[1] * x + e[5] * y + e[9] * z + e[13],
          e[2] * x + e[6] * y + e[10] * z + e[14],
        );
      }

      final index = geometry.index;
      final count = index == null ? position.count : index.count;
      for (var offset = 0; offset + 2 < count; offset += 3) {
        if ((offset & 3071) == 3069) {
          await Future<void>.delayed(Duration.zero);
          if (_disposed) return;
        }
        final ia = index == null ? offset : index.getX(offset)!.toInt();
        final ib = index == null ? offset + 1 : index.getX(offset + 1)!.toInt();
        final ic = index == null ? offset + 2 : index.getX(offset + 2)!.toInt();
        final a = worldVertex(ia);
        final b = worldVertex(ib);
        final c = worldVertex(ic);
        final abX = b.x - a.x;
        final abZ = b.z - a.z;
        final acX = c.x - a.x;
        final acZ = c.z - a.z;
        final normalY = abZ * acX - abX * acZ;
        if (normalY.abs() < 1e-6) continue;
        includeWorldVertex(a);
        includeWorldVertex(b);
        includeWorldVertex(c);
        sourceVertexVisits += 3;
        sourceTriangleCount++;
        triangles.add(MainIslandGroundTriangle(
          a.x, a.y, a.z,
          b.x, b.y, b.z,
          c.x, c.y, c.z,
          kind: source.kind,
        ));
      }
    }

    if (triangles.isEmpty) {
      debugPrint('⚠️ main-island ground sampler unavailable: no meadow triangles');
      return;
    }
    _groundSurface = MainIslandGroundSurface(
      outline: kNatureOutline,
      triangles: triangles,
    );
    _auditNatureInstanceAnchors();
    // Probe the three previously reported NW coverage gaps against the actual
    // transformed, walkable triangles. heightAt performs barycentric
    // point-in-triangle sampling; the two boundary distances keep shell
    // containment separate from meadow coverage.
    _groundSpatialDiagnostics.clear();
    const knownGapProbes = <(double, double)>[
      (-75.0, 71.0),
      (-75.0, 68.0),
      (-77.0, 66.0),
    ];
    for (final probe in knownGapProbes) {
      final x = probe.$1, z = probe.$2;
      final inShell = _groundSurface!.contains(x, z);
      final height = _groundSurface!.heightAt(x, z);
      final shellDistance =
          MainIslandGroundSurface.distanceToBoundary(kNatureOutline, x, z);
      final nearestMeadowEdge =
          _groundSurface!.nearestWalkableBoundaryPoint(x, z);
      final meadowDistance = nearestMeadowEdge?.distance ?? double.infinity;
      _groundSpatialDiagnostics.add(
        'GROUND POINT | X=${x.toStringAsFixed(1)} Z=${z.toStringAsFixed(1)} '
        'shell=${inShell ? "inside" : "outside"} '
        'triangle=${height == null ? "uncovered" : "covered"} '
        'Y=${height?.toStringAsFixed(3) ?? "n/a"} '
        'shell-edge=${shellDistance.toStringAsFixed(2)} '
        'meadow-edge=${meadowDistance.toStringAsFixed(2)} '
        'nearest-edge=${nearestMeadowEdge == null ? "n/a" :
          "(${nearestMeadowEdge.ax.toStringAsFixed(2)},${nearestMeadowEdge.az.toStringAsFixed(2)})"
          "->(${nearestMeadowEdge.bx.toStringAsFixed(2)},${nearestMeadowEdge.bz.toStringAsFixed(2)})"
          " closest=(${nearestMeadowEdge.x.toStringAsFixed(2)},${nearestMeadowEdge.z.toStringAsFixed(2)})"}',
      );
    }
    final uncoveredLocations = <List<double>>[];
    final shellEdgeLocations = <List<double>>[];
    final interiorLocations = <List<double>>[];
    final uncoveredEdgeSamples = <({double x, double z, double distance})>[];
    final terrainCoreGapChecks = <({double x, double z, double? height})>[];
    final exclusionCounts = <String, int>{};
    final exclusionExamples = <String, List<String>>{};
    final coverage = _groundSurface!.auditCoverage(
      step: 2.5,
      // The same classifier used to cut the rendered mesh defines the
      // expected walkable domain. The plateau is intentionally excluded too.
      include: (x, z) => !_isProceduralMeadowPointFast(x, z),
      shellEdgeTolerance: 5.0,
      onExcluded: (x, z) {
        final reason = _proceduralMeadowExclusionAt(x, z) ?? 'unknown';
        exclusionCounts.update(reason, (count) => count + 1, ifAbsent: () => 1);
        final examples = exclusionExamples.putIfAbsent(reason, () => <String>[]);
        if (examples.length < 2) {
          examples.add('(${x.toStringAsFixed(0)},${z.toStringAsFixed(0)})');
        }
      },
      onUncovered: (x, z) {
        final point = <double>[x, z];
        final edgeDistance =
            _groundSurface!.distanceToWalkableBoundary(x, z);
        uncoveredEdgeSamples.add((x: x, z: z, distance: edgeDistance));
        // This audit samples imported walkable triangles, not the rendered
        // procedural Terrain Core. Cross-check every legacy gap against the
        // exact mesh currently drawing the meadow beneath it.
        terrainCoreGapChecks.add((
          x: x,
          z: z,
          height: _mainIslandTerrainCore.sampleAt(x, z)?.height,
        ));
        if (MainIslandGroundSurface.distanceToBoundary(kNatureOutline, x, z) <= 5.0) {
          if (shellEdgeLocations.length < 12) shellEdgeLocations.add(point);
        } else if (interiorLocations.length < 12) {
          interiorLocations.add(point);
        }
      },
    );
    uncoveredLocations
      ..addAll(interiorLocations)
      ..addAll(shellEdgeLocations);
    final firstLocations = uncoveredLocations
        .take(3)
        .map((point) =>
            '(${point[0].toStringAsFixed(0)},${point[1].toStringAsFixed(0)})')
        .join(' ');
    final edgeDistances = uncoveredEdgeSamples
        .map((sample) => sample.distance).toList();
    final nearestEdge = edgeDistances.isEmpty ? null : edgeDistances.reduce(min);
    final farthestEdge = edgeDistances.isEmpty ? null : edgeDistances.reduce(max);
    final farthestSamples = uncoveredEdgeSamples.toList()
      ..sort((a, b) => b.distance.compareTo(a.distance));
    final farthestLocations = farthestSamples.take(3).map((sample) =>
      '(${sample.x.toStringAsFixed(0)},${sample.z.toStringAsFixed(0)}):'
      '${sample.distance.toStringAsFixed(1)}').join(' ');
    _groundCoverageStatus =
        'LEGACY WALKABLE COVERAGE ${(coverage.coverageRatio * 100).toStringAsFixed(1)}% '
        '· gaps ${coverage.uncoveredSamples}'
        ' · shell-edge ${coverage.shellEdgeUncoveredSamples}'
        ' · interior ${coverage.interiorUncoveredSamples}'
        ' · mesh-edge ${nearestEdge?.toStringAsFixed(2) ?? "n/a"}..'
        '${farthestEdge?.toStringAsFixed(2) ?? "n/a"}'
        '${farthestLocations.isEmpty ? '' : ' · far $farthestLocations'}'
        '${firstLocations.isEmpty ? '' : ' · $firstLocations'}';
    final exclusionSummary = ['lake', 'mountain', 'plateau', 'river']
        .map((kind) {
          final examples = exclusionExamples[kind] ?? const <String>[];
          return '$kind=${exclusionCounts[kind] ?? 0}'
              '${examples.isEmpty ? '' : ':${examples.join('/')}'}';
        }).join(' ');
    final gapExamples = interiorLocations
        .take(8)
        .map((point) =>
            '(${point[0].toStringAsFixed(1)},${point[1].toStringAsFixed(1)})')
        .join(' ');
    _recordPrototypeDiagnostic(
      'TERRAIN AUDIT | surface=legacy-walkable-sampler '
      'expected=${coverage.expectedSamples} '
      'covered=${coverage.coveredSamples} gaps=${coverage.uncoveredSamples} '
      'interior=${coverage.interiorUncoveredSamples} '
      'shell=${coverage.shellEdgeUncoveredSamples} '
      'excluded[$exclusionSummary] interiorSamples[$gapExamples]',
    );
    final coreCovered = terrainCoreGapChecks
        .where((sample) => sample.height != null)
        .length;
    final coreMissing = terrainCoreGapChecks.length - coreCovered;
    final coreGapExamples = terrainCoreGapChecks
        .take(8)
        .map((sample) =>
            '(${sample.x.toStringAsFixed(1)},${sample.z.toStringAsFixed(1)}):'
            '${sample.height?.toStringAsFixed(3) ?? "missing"}')
        .join(' ');
    _recordPrototypeDiagnostic(
      'TERRAIN CORE GAP CROSSCHECK | legacyUncovered=${terrainCoreGapChecks.length} '
      'coreCovered=$coreCovered coreMissing=$coreMissing '
      'samples[$coreGapExamples]',
    );
    if (reconcileObjects) _reconcileObjectsWithMainIslandGround();
    debugPrint(
      '🗺 main-island ground sampler ready | '
      'meshes=${_groundSurfaceMeshes.length} triangles=${triangles.length} '
      'sourceVertices=$sourceVertexVisits sourceTriangles=$sourceTriangleCount '
      'worldBoundsX=${groundMinX?.toStringAsFixed(2)}..${groundMaxX?.toStringAsFixed(2)} '
      'worldBoundsY=${groundMinY?.toStringAsFixed(2)}..${groundMaxY?.toStringAsFixed(2)} '
      'worldBoundsZ=${groundMinZ?.toStringAsFixed(2)}..${groundMaxZ?.toStringAsFixed(2)} '
      'cells=${_groundSurface!.indexedCellCount} '
      'coverage=${coverage.coveredSamples}/${coverage.expectedSamples} '
      '(${(coverage.coverageRatio * 100).toStringAsFixed(1)}%) '
      'uncovered=${coverage.uncoveredSamples} '
      'nearestWalkableBoundary=${nearestEdge?.toStringAsFixed(3) ?? "n/a"}..'
      '${farthestEdge?.toStringAsFixed(3) ?? "n/a"} '
      'height=${coverage.minimumHeight?.toStringAsFixed(3) ?? "n/a"}..'
      '${coverage.maximumHeight?.toStringAsFixed(3) ?? "n/a"}',
    );
    if (coverage.coverageRatio < 0.985) {
      final locations = uncoveredLocations
          .map((point) =>
              '(${point[0].toStringAsFixed(1)}, ${point[1].toStringAsFixed(1)})')
          .join(' ');
      debugPrint(
        '⚠️ main-island ground has measurable uncovered samples | '
        'first=${locations.isEmpty ? "n/a" : locations}',
      );
    }
  }

  /// Re-seat foliage and already-restored rewards after the real GLB surface
  /// has loaded. No persisted position is changed until a triangle is found.
  void _reconcileObjectsWithMainIslandGround() {
    final surface = _groundSurface;
    if (surface == null) return;

    final keptCover = <({three.Object3D object, double offset})>[];
    for (final cover in _groundCoverObjects) {
      final x = cover.object.position.x;
      final z = cover.object.position.z;
      final sample = surface.sampleAt(x, z);
      if (sample == null || !surface.contains(x, z)) {
        _scene.remove(cover.object);
        continue;
      }
      cover.object.position.y = sample.height + cover.offset;
      _alignObjectToGroundNormal(cover.object, sample);
      keptCover.add(cover);
    }
    _groundCoverObjects
      ..clear()
      ..addAll(keptCover);

    var savedChanged = false;
    for (final model in _animatedModels) {
      final x = model.mesh.position.x;
      final z = model.mesh.position.z;
      final plateauDx = (x - _kPlateauX) / _kPlateauRadiusX;
      final plateauDz = (z - _kPlateauZ) / _kPlateauRadiusZ;
      final onPlateau = plateauDx * plateauDx + plateauDz * plateauDz < 1.0;
      final sample = onPlateau
          ? _sampleMainIslandGround(x, z)
          : surface.sampleAt(x, z);
      if (sample == null) continue;
      final y = sample.height;
      model.mesh.position.y = y;
      final old = model.entry;
      if (old == null || (old.y - y).abs() < 0.001) continue;
      final updated = _SavedEntry(
        old.type, old.x, y, old.z,
        tier: old.tier,
        stage: old.stage,
        isDecor: old.isDecor,
        expiresAt: old.expiresAt,
      );
      final index = _savedEntries.indexOf(old);
      if (index >= 0) _savedEntries[index] = updated;
      model.entry = updated;
      savedChanged = true;
    }
    if (savedChanged) _writeSaved();
  }

  /// يسجّل أصلًا غير متزامنًا في حاجب أول إقلاع (B3).
  ///
  /// كل بناء يزيد العدّاد قبل أن يبدأ وينقص عند اكتماله — نجاحًا أو فشلًا —
  /// فلا يُكشف المشهد قبل آخر شبكة. `catchError` يمنع خطأ أصل واحد من إسقاط
  /// العدّاد، والمهلة الزمنية في [initPage] شبكة أمان أخيرة.
  void _trackAsset(Future<void> work, {String label = 'scene-asset'}) {
    _assetsTotal++;
    unawaited(
      work
          .catchError((Object e) {
            _recordPrototypeDiagnostic(
              'SCENE ASSET ERROR | asset=$label type=${e.runtimeType} error=$e',
            );
            debugPrint('⚠️ scene asset failed ($label): $e');
          })
          .whenComplete(() {
            if (_disposed) return;
            _assetsDone++;
            if (_assetsDone >= _assetsTotal) {
              _markSceneReady();
            } else if (mounted) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && !_sceneReady) setState(() {});
              });
            }
          }),
    );
  }

  void _markSceneReady() {
    if (_sceneReady || _disposed) return;
    _sceneReady = true;
    debugPrint('✅ scene ready ($_assetsDone/$_assetsTotal)');
    if (mounted) setState(() {});
    // تلاشي الحاجب ثم إزالته من الشجرة: إبقاؤه شفافًا يترك طبقة تُبنى في
    // كل setState بلا فائدة.
    Future<void>.delayed(const Duration(milliseconds: 620), () {
      if (!mounted || _disposed) return;
      setState(() => _gateDismissed = true);
    });
  }

  void _buildSculptedTerrain() {
    _logStartup('sculpted_terrain:start');
    final terrainGroup = three.Group();
    final natureEnvironmentGroup = three.Group();
    final natureGroundGroup = three.Group();
    terrainGroup.add(natureEnvironmentGroup);
    terrainGroup.add(natureGroundGroup);

    // Keep the walkable meadow isolated from trees, lakes and mountains.
    // The preview can then replace only the three ground meshes without
    // rebuilding the rest of the 3D scene or touching persisted garden objects.
    _trackAsset(_buildNatureIsland(natureEnvironmentGroup));
    _trackAsset(_buildMainIslandGround(natureGroundGroup));
    _logStartup('sculpted_terrain:async_builds_dispatched');

    // كومة التراب تحت الشجرة: مادة واحدة يشترك فيها كل النماذج، فتُنشأ هنا كي
    // تلتقط خامة الطحلب عند وصولها بدل أن تُنشأ متأخرًا بلا خامة.
    _moundMat = three.MeshPhongMaterial({
      "color": 0x7C8A64,
      "emissive": 0x0B1208,
      "shininess": 6,
      "flatShading": false,
    });

    // Elevated East Bluff for Mosque / Palaces
    // التلّ نفسه صخرة داكنة، وسطحه المرج: قرص منفصل فوق الأسطوانة. تكرار
    // الخامة على وجهَي الأسطوانة بمعامل واحد مستحيل عمليًا — الوجه الجانبي
    // محيطه ~١٩٠ وحدة والغطاء عرضه ٧٣ — فتظهر عصابات على أحدهما. فصل السطح
    // يسمح لكل منهما بتكراره الصحيح.
    final palacePlateauMat = three.MeshPhongMaterial({
      "color": 0x2A6B44,
      "emissive": 0x061A0E,
      "specular": 0x1E3A28,
      "shininess": 10,
      "flatShading": false,
    });
    final palaceBluffGeo = three.CylinderGeometry(28, 33, _kPlateauHeight, 20);
    palaceBluffGeo.computeVertexNormals();
    final palaceBluff = three.Mesh(palaceBluffGeo, palacePlateauMat);
    palaceBluff.position.set(_kPlateauX, _kPlateauHeight / 2, _kPlateauZ);
    // الأسطوانة دائرية والمطلوب بيضاوي: كل محور يُقاس على نصف قطره الأصلي.
    palaceBluff.scale.set(
      _kPlateauRadiusX / 33.0,
      1.0,
      _kPlateauRadiusZ / 33.0,
    );
    _plateauBluffMesh = palaceBluff;
    terrainGroup.add(palaceBluff);

    // سطح الهضبة الاحتياطي: قرص مصمت بلون العشب، يظهر فقط إن فشل تحميل
    // موديل الهضبة (وإلا `_plateauTopMesh.visible = false`). لا خامة عليه،
    // فتكرار UV لا معنى له.
    final plateauTopMat = three.MeshPhongMaterial({
      "color": 0x5E9C6E,
      "emissive": 0x081A10,
      "specular": 0x243024,
      "shininess": 8,
      "flatShading": false,
    });
    final plateauTopGeo = three.CircleGeometry(radius: 28, segments: 40);
    final plateauTop = three.Mesh(plateauTopGeo, plateauTopMat);
    plateauTop.rotation.x = -three.Math.pi / 2;
    plateauTop.position.set(_kPlateauX, _kPlateauHeight + 0.02, _kPlateauZ);
    plateauTop.scale.set(_kPlateauRadiusX / 28.0, _kPlateauRadiusZ / 28.0, 1);
    _plateauTopMesh = plateauTop;
    terrainGroup.add(plateauTop);

    // بقع الطحلب والتراب لم تبقَ: المرج الآن بلاطات مرسومة فيها الحصى
    // والأعشاب نفسها، فقرص داكن فوقها يُقرأ وصمة لا تنوّعًا. مادة الكومة
    // وحدها باقية لأن نماذج الشجر الإجرائية تضعها تحت جذعها.

    _scene.add(terrainGroup);
    _buildIslandShell(terrainGroup);
    _buildNaturePackIslands(terrainGroup);
    _trackAsset(_buildPlateauModel());
    // الرصف يُبنى مستقلًا عن تحميل موديل الهضبة: ارتفاعه ثابت ٢٫٧٦ وسطح
    // الموديل المقيس يقع بين ٢٫٧٥ و٢٫٩٧ في هذا النطاق، فلو تأخّر التحميل
    // أو فشل يبقى الرصف في مكانه الصحيح على القرص الاحتياطي.
    _trackAsset(_buildPlateauPaving(terrainGroup));

    // Ground-aligned vegetation is built after Terrain Core publishes its sampler.
    _buildMeadowUnderstory();

    // 4. Crystalline Geode Rock Formations on the Meadow
    _buildCrystalGeodes();

    // 5. الجسر والزنابق: الماء الآن بحيرتان داخل الجزيرة، فالجسر يعبر الوسطى
    // والزنابق تطفو على سطحيهما.
    _trackAsset(_buildStoneBridge());
    _buildWaterLilies();

    // 6. النهر السماوي: من قدم شلال M15 غربًا بين البحيرتين ثم إلى شلال
    // حافة الجزيرة. يُسجَّل في حاجب الإقلاع لأن خامته تُفكّ ترميزها.
    _trackAsset(_buildCelestialRiver(), label: 'celestial-river');

    // 7. خامات الجرف والكومة: تُحمَّل بعد بناء المواد فلا يتأخر أول إطار.
    _trackAsset(_loadGroundTextures());
  }

  // =========================================================================
  // 🏝 2ب. الجزيرة الطافية — جرف صخري تحت المرج وجزر صغيرة حولها
  // =========================================================================

  /// مركز محيط الجزيرة: نقطة الارتكاز التي تنكمش حولها حلقات الجرف.
  ///
  /// المحيط نفسه مُستخرج من مثلثات المرج والجبال والشواطئ في `nature_layout`،
  /// فهو يطابق حدّ الأرض الفعلي لا مستطيلًا حولها. الشكل الناتج عضوي غير منتظم،
  /// والانكماش حول المركز يبقيه كذلك في كل حلقة.
  List<double> get _outlineCenter {
    var sx = 0.0;
    var sz = 0.0;
    for (final p in kNatureOutline) {
      sx += p[0];
      sz += p[1];
    }
    return <double>[sx / kNatureOutline.length, sz / kNatureOutline.length];
  }

  /// محيط الجزيرة بعد سحبه للخارج ([scale] > 1) أو للداخل (< 1) حول مركزه.
  List<double> _scaledOutline(double scale) {
    final c = _outlineCenter;
    final out = <double>[];
    for (final p in kNatureOutline) {
      out
        ..add(c[0] + (p[0] - c[0]) * scale)
        ..add(c[1] + (p[1] - c[1]) * scale);
    }
    return out;
  }

  /// جدار الجزيرة: حلقات متراصّة تبدأ عند حدّ الأرض وتضيق إلى نقطة.
  ///
  /// [profile] صفوف `[y, معامل الانكماش]`. الحلقة الأولى عند حدّ المرج نفسه
  /// بلا زيادة تُذكر (٠٫٤ وحدة): أي فراغ بمحاذاة الحافة يُرى منه ما تحت الجزيرة،
  /// ثم حلقة **بارزة ٣٪** تهبط ٢٥ سم فقط فتُقرأ من فوق كإطار حجري حول العشب،
  /// وبعدها تغور القشرة للداخل حتى نقطة على عمق ٥٧.
  ///
  /// [tile] طول ضلع المربع الذي تغطيه نسخة واحدة من الخامة (٢٦ وحدة)، فتكرار
  /// الـUV يُحسب من المحيط الفعلي لا من مساحة المستطيل المحيط به.
  three.Mesh _islandShellMesh({
    required List<List<double>> profile,
    required double tile,
    required three.Material material,
  }) {
    final samples = kNatureOutline.length;
    final center = _outlineCenter;
    final positions = <double>[];
    final uvs = <double>[];
    final indices = <int>[];

    final first = _scaledOutline(profile.first[1]);
    var perimeter = 0.0;
    var avgRadius = 0.0;
    for (var i = 0; i < samples; i++) {
      final j = (i + 1) % samples;
      final dx = first[j * 2] - first[i * 2];
      final dz = first[j * 2 + 1] - first[i * 2 + 1];
      perimeter += sqrt(dx * dx + dz * dz);
      final rx = first[i * 2] - center[0];
      final rz = first[i * 2 + 1] - center[1];
      avgRadius += sqrt(rx * rx + rz * rz);
    }
    avgRadius /= samples;
    final uRepeat = max(1.0, (perimeter / tile).roundToDouble());

    var v = 0.0;
    for (var ring = 0; ring < profile.length; ring++) {
      final p = profile[ring];
      if (ring > 0) {
        final prev = profile[ring - 1];
        final dy = prev[0] - p[0];
        final shrink = (prev[1] - p[1]) * avgRadius;
        v += sqrt(dy * dy + shrink * shrink) / tile;
      }

      final contour = _scaledOutline(p[1]);
      // تمويج يظهر مع العمق فقط: الحلقة العليا يجب أن تبقى مطابقة لحدّ الأرض،
      // وما تحتها يصير صخرًا غير منتظم بدل مخروط رياضي أملس.
      final depth = -p[0];
      final wobble = depth <= MainIslandStyle.cliffWobbleStartDepth
          ? 0.0
          : min(
              MainIslandStyle.cliffWobbleMax,
              (depth - MainIslandStyle.cliffWobbleStartDepth) *
                  MainIslandStyle.cliffWobbleDepthRate,
            );
      final ledgeVariation = depth <= MainIslandStyle.cliffWobbleStartDepth
          ? 0.0
          : min(
              MainIslandStyle.cliffLedgeVerticalVariation,
              (depth - MainIslandStyle.cliffWobbleStartDepth) *
                  MainIslandStyle.cliffLedgeDepthRate,
            );

      for (var i = 0; i < samples; i++) {
        var x = contour[i * 2];
        var z = contour[i * 2 + 1];
        final theta = atan2(z - center[1], x - center[0]);
        if (wobble > 0) {
          // Large broken rock faces first; finer erosion only modulates their edges.
          final broadFace =
              0.48 * sin(3.0 * theta + depth * 0.055 + 0.6) +
              0.27 * sin(5.0 * theta - depth * 0.035 + 1.7) +
              0.15 * sin(9.0 * theta + depth * 0.08 - 0.4) +
              0.07 * sin(15.0 * theta + depth * 0.12) +
              0.03 * sin(23.0 * theta - depth * 0.09);
          final directionalBreak =
              0.045 * sin(2.0 * theta + 0.8) +
              0.025 * cos(3.0 * theta - 1.1);
          final w = 1.0 + wobble * (broadFace + directionalBreak);
          x = center[0] + (x - center[0]) * w;
          z = center[1] + (z - center[1]) * w;
        }
        // The strata are not perfectly level: each broad rock face settles
        // by a small, depth-dependent amount, while the meadow rim stays exact.
        final ledgePhase =
            0.58 * sin(2.0 * theta + depth * 0.035) +
            0.29 * sin(5.0 * theta - depth * 0.022 + 1.4) +
            0.13 * sin(9.0 * theta + depth * 0.061 - 0.7);
        final y = p[0] + ledgeVariation * ledgePhase;
        positions.addAll([x, y, z]);
        uvs.addAll([i / samples * uRepeat, v]);
      }
    }

    for (var ring = 0; ring < profile.length - 1; ring++) {
      for (var i = 0; i < samples; i++) {
        final next = (i + 1) % samples;
        final a = ring * samples + i;
        final b = ring * samples + next;
        final c = (ring + 1) * samples + i;
        final d = (ring + 1) * samples + next;
        // (a,b,c) و(b,d,c): الناظم إلى الخارج. الترتيب المعتاد (a,c,b) يقلبها
        // إلى الداخل فيُقصّ الجرف كله ويظهر المشهد بلا قاعدة.
        indices.addAll([a, b, c, b, d, c]);
      }
    }

    // قاعدة سفلية مفلطحة بدل سنّ مخروطي طويل: الحلقة الأخيرة تحتفظ
    // بعرضها، والمروحة تهبط ٤٥ سم فقط لإغلاق القشرة دون تحويلها إلى وتد.
    final lastRing = (profile.length - 1) * samples;
    final centerIndex = positions.length ~/ 3;
    positions.addAll([
      center[0],
      profile.last[0] - MainIslandStyle.cliffBottomCapDrop,
      center[1],
    ]);
    uvs.addAll([
      0.0,
      v + MainIslandStyle.cliffBottomCapDrop / tile,
    ]);
    for (var i = 0; i < samples; i++) {
      indices.addAll([centerIndex, lastRing + i, lastRing + (i + 1) % samples]);
    }

    final geometry = three.BufferGeometry();
    geometry.setAttribute(
      'position',
      three.Float32BufferAttribute(Float32Array.from(positions), 3),
    );
    geometry.setAttribute(
      'uv',
      three.Float32BufferAttribute(Float32Array.from(uvs), 2),
    );
    geometry.setIndex(indices);
    geometry.computeVertexNormals();
    return three.Mesh(geometry, material);
  }

  /// مادة الجرف، تُنشأ مرة واحدة ويستعملها الجرف وسيقان الجبال.
  ///
  /// اللون في الخامة لا في المادة: المادة بيضاء، والخامة باردة، وشمس الظهيرة
  /// تحذف نصف الأزرق فيخرج الصخر رماديًا دافئًا لا أصفر. `emissive` خفيف لأن
  /// وجه الجرف يواجه عكس الشمس دائمًا.
  three.MeshPhongMaterial _cliffMaterial() {
    return _cliffMat ??= three.MeshPhongMaterial({
      "color": 0xFFFFFF,
      "emissive": 0x141A22,
      "specular": 0x1C2026,
      "shininess": 5,
      "flatShading": false,
    });
  }

  /// الجرف الذي يحوّل الأرض المسطحة إلى قطعة مقتطعة من جبل.
  ///
  /// القاعدة عند المرج ٢٨٠×١٨٠، وأول حلقة مطابقة لحدّه بالضبط (بلا زيادة: أي
  /// فراغ بمحاذاة الحافة يُرى منه ما تحت الجزيرة)، ثم **حافة صخرية بارزة**
  /// تتوسّع ٤٫٥ وحدة للخارج وتهبط ٠٫٣٥ فقط، فتُرى من فوق كإطار حجري حول العشب.
  /// هذه الحافة هي ما يجعل الشكل يُقرأ جزيرةً من زاوية اللاعب: القشرة نفسها
  /// تهبط للداخل ولا تُرى من أعلى، وقضيب الكاميرا لا ينزل تحت مستوى العشب.
  /// بعدها تغور القشرة للداخل حتى نقطة على عمق ٥٦.
  void _buildIslandShell(three.Group parent) {
    // [y, معامل الانكماش حول مركز المحيط]
    final profile = MainIslandStyle.cliffProfile;

    parent.add(
      _islandShellMesh(
        profile: profile,
        tile: 26.0,
        material: _cliffMaterial(),
      ),
    );
  }

  /// يثبّت موديلًا من حزمة الطبيعة بعد تحميله.
  ///
  /// [baseAligned] يضع **قاعدة** الموديل عند [y] بدل مركزه: الجبال المحيطية
  /// تُغرس في الأفق فتقف على قاعدتها، والجزر الطافية تُعلَّق حول مركزها.
  ///
  /// كل موديلات الحزمة تحمل خامتين مسطّحتين من `prep_nature_pack_glb.py`
  /// (طحلب علوي وصخر جانبي) بلا أي خريطة، فلا تحتاج `makeTexturesUploadable`
  /// أكثر من تمريرة آمنة.
  Future<dynamic> _loadNaturePackGlb(String path) async {
    // Flutter's AssetBundle resolves web assets through AssetManifest. This
    // avoids three_dart's browser FileLoader/XHR path, whose callbacks are
    // currently left pending for these bundled GLBs on GitHub Pages.
    // AssetBundle reads on the web can be delayed independently of GLTF
    // parsing. PROD #267/#268 showed intermittent >30s reads for small,
    // valid bundled files that succeeded on a later placement. Keep the
    // asset-read budget separate from the parser budget so the diagnostics
    // identify the stage that actually stalled.
    final assetWatch = Stopwatch()..start();
    final data = await rootBundle.load(path).timeout(
      const Duration(seconds: 60),
      onTimeout: () {
        _recordPrototypeDiagnostic(
          'GLB ASSET TIMEOUT $path | waitMs=${assetWatch.elapsedMilliseconds}',
        );
        throw TimeoutException('AssetBundle load timeout after 60s: $path');
      },
    );
    _recordPrototypeDiagnostic(
      'GLB BYTES $path | bytes=${data.lengthInBytes} '
      'assetLoadMs=${assetWatch.elapsedMilliseconds}',
    );
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    final completer = Completer<dynamic>();
    final parseWatch = Stopwatch()..start();
    try {
      final loader = three_jsm.GLTFLoader();
      final parseResult = loader.parse(
        bytes,
        '',
        (gltf) {
          _recordPrototypeDiagnostic(
            'GLB PARSE CALLBACK $path | parseMs=${parseWatch.elapsedMilliseconds}',
          );
          if (!completer.isCompleted) completer.complete(gltf);
        },
        (error) {
          _recordPrototypeDiagnostic('GLB PARSE ERROR CALLBACK $path | $error');
          if (!completer.isCompleted) {
            completer.completeError(error ?? StateError('GLB parse failed'));
          }
        },
      );
      _recordPrototypeDiagnostic(
        'GLB PARSE RETURN $path | type=${parseResult.runtimeType}',
      );
      // Some three_dart builds expose parse as an async operation rather
      // than the callback-only API used by upstream three.js. Observe that
      // Future too; otherwise parser exceptions/completion are lost and the
      // outer timeout masks the real result.
      if (parseResult is Future) {
        parseResult.then((value) {
          _recordPrototypeDiagnostic(
            'GLB PARSE FUTURE COMPLETE $path | value=${value.runtimeType}',
          );
          if (!completer.isCompleted && value != null) {
            completer.complete(value);
          }
        }, onError: (Object error, StackTrace stackTrace) {
          _recordPrototypeDiagnostic(
            'GLB PARSE FUTURE ERROR $path | $error\n$stackTrace',
          );
          if (!completer.isCompleted) {
            completer.completeError(error, stackTrace);
          }
        });
      }
    } catch (error, stackTrace) {
      if (!completer.isCompleted) {
        completer.completeError(error, stackTrace);
      }
    }
    return completer.future.timeout(
      const Duration(seconds: 30),
      onTimeout: () {
        _recordPrototypeDiagnostic(
          'GLB PARSE TIMEOUT $path | parseMs=${parseWatch.elapsedMilliseconds}',
        );
        throw TimeoutException('GLTF parse timeout after 30s: $path');
      },
    );
  }

  Future<three.Object3D> _loadNaturePackTemplate(String path) async {
    final cached = _naturePackTemplateCache[path];
    if (cached != null) {
      _recordPrototypeDiagnostic('GLB TEMPLATE CACHE HIT $path');
      return cached;
    }

    late final Future<three.Object3D> pending;
    pending = () async {
      _recordPrototypeDiagnostic('GLB ROOTBUNDLE START $path');
      final gltf = await _loadNaturePackGlb(path);
      final scene = gltf?['scene'];
      if (scene is! three.Object3D) {
        throw StateError('GLB parser returned no scene for $path');
      }
      scene.traverse((child) {
        if (child is three.Mesh) {
          final materials = child.material is List
              ? child.material as List
              : [child.material];
          for (final mat in materials) {
            if (mat == null) continue;
            mat.side = three.DoubleSide;
            mat.metalness = 0.0;
            mat.emissive?.setHex(0x0C0C0C);
            mat.needsUpdate = true;
          }
        }
      });
      makeTexturesUploadable(scene);
      // three_dart's Object3D.clone fails on Uint32BufferAttribute indices.
      // Existing staged-model loading already uses this lossless conversion
      // for these low-poly assets before cloning. Normalize the cached
      // template once so every placement can safely share its geometry.
      makeModelCloneable(scene);
      _recordPrototypeDiagnostic('GLB TEMPLATE CLONE SAFE $path');
      return scene;
    }();

    _naturePackTemplateCache[path] = pending;
    try {
      return await pending;
    } catch (_) {
      if (identical(_naturePackTemplateCache[path], pending)) {
        _naturePackTemplateCache.remove(path);
      }
      rethrow;
    }
  }

  void _addFloatingIslandUnderside(
    three.Group holder, {
    required double halfWidth,
    required double halfHeight,
    required double halfDepth,
  }) {
    // A broad, flattened ellipsoid reads as a rounded rock shelf—not a spike.
    final widthFactor = (halfWidth / 18.0).clamp(0.78, 1.35).toDouble();
    final depthFactor = (halfDepth / 18.0).clamp(0.78, 1.35).toDouble();
    final keel = three.Mesh(_floatingRoundedGeometry, _floatingKeelMaterial)
      ..name = 'archipelago_rounded_rock_keel'
      ..position.set(0, -halfHeight - ArchipelagoStyle.keelCenterDrop, 0)
      ..scale.set(halfWidth * ArchipelagoStyle.keelHorizontalOverhang,
        ArchipelagoStyle.keelVerticalRadius,
        halfDepth * ArchipelagoStyle.keelHorizontalOverhang);
    holder.add(keel);
    _floatingIsletDetailMeshes++;

    // One silhouette-breaking rock accent per islet is enough at this camera
    // distance; three separate shard meshes per island added draw calls with
    // almost no readable contribution.
    const shards = <({double x, double y, double z, double sx, double sy, double sz})>[
      (x: -0.30, y: -3.3, z: 0.22, sx: 0.28, sy: 0.20, sz: 0.25),
    ];
    for (final spot in shards) {
      final shard = three.Mesh(_floatingShardGeometry, _floatingShardMaterial)
        ..name = 'archipelago_rounded_rock_shard'
        ..position.set(
          spot.x * halfWidth,
          -halfHeight + spot.y,
          spot.z * halfDepth,
        )
        ..scale.set(
          spot.sx * widthFactor,
          spot.sy,
          spot.sz * depthFactor,
        );
      holder.add(shard);
      _floatingIsletDetailMeshes++;
    }
  }

  /// Soft moss cap hides the needle-like apex while keeping a low-poly finish.
  void _addFloatingIslandSoftCrown(
    three.Group holder, {
    required double halfWidth,
    required double halfHeight,
    required double halfDepth,
  }) {
    final crown = three.Mesh(
      _floatingRoundedGeometry,
      _floatingSoftCrownMaterial,
    )
      ..name = 'archipelago_rounded_moss_crown'
      ..position.set(0, halfHeight * ArchipelagoStyle.mossCrownCenterRatio, 0)
      ..scale.set(
        halfWidth * ArchipelagoStyle.mossCrownHorizontalRatio,
        halfHeight * ArchipelagoStyle.mossCrownVerticalRatio,
        halfDepth * ArchipelagoStyle.mossCrownHorizontalRatio,
      );
    holder.add(crown);
    _floatingIsletDetailMeshes++;
  }

  /// Tiny, rounded tree clusters give the meadow islets a readable life scale.
  void _addFloatingIslandGroves(
    three.Group holder, {
    required double halfWidth,
    required double halfHeight,
    required double halfDepth,
  }) {
    // Two readable grove clusters preserve the islet identity at the
    // production camera distance without six extra mesh submissions.
    const trees = <({double x, double z, double scale})>[
      (x: -0.30, z: 0.12, scale: 1.00),
      (x: 0.24, z: 0.22, scale: 0.82),
    ];
    for (final spot in trees) {
      final x = halfWidth * spot.x;
      final z = halfDepth * spot.z;
      final trunk = three.Mesh(
        three.CylinderGeometry(0.10, 0.16, 1.35, 6),
        _floatingGroveTrunkMaterial,
      )
        ..name = 'archipelago_meadow_tree_trunk'
        ..position.set(x, halfHeight + 0.66, z)
        ..scale.setScalar(spot.scale);
      final crown = three.Mesh(
        three.IcosahedronGeometry(0.78, 1),
        _floatingGroveLeafMaterial,
      )
        ..name = 'archipelago_meadow_tree_crown'
        ..position.set(x, halfHeight + 1.55 * spot.scale, z)
        ..scale.set(1.0 * spot.scale, 0.92 * spot.scale, 1.0 * spot.scale);
      holder.add(trunk);
      holder.add(crown);
      _floatingIsletDetailMeshes += 2;
    }
  }

  void _placeNatureModel({
    required three.Group parent,
    required String path,
    required double x,
    required double y,
    required double z,
    required double scale,
    double tiltX = 0,
    double tiltZ = 0,
    double spin = 0,
    bool baseAligned = false,
    bool animateFloat = false,
    double floatSpeed = 0,
  }) {
    _natureLoadStarted++;
    _recordPrototypeDiagnostic('GLB QUEUED $path | pos=($x,$y,$z) scale=$scale');

    // Two bounded lanes prevent a stalled AssetBundle read from blocking
    // every later placement, without launching all six GLTF parses at once.
    final useSecondary = _nextNatureGlbUsesSecondary;
    _nextNatureGlbUsesSecondary = !_nextNatureGlbUsesSecondary;
    final queue = useSecondary
        ? _natureGlbQueueSecondary
        : _natureGlbQueuePrimary;
    final scheduled = queue.then((_) async {
      try {
        if (_disposed) return;
        final template = await _loadNaturePackTemplate(path);
        if (_disposed) return;
        final box = three.Box3().setFromObject(template);
        final center = box.getCenter(three.Vector3());
        if (!center.x.isFinite || !center.y.isFinite || !center.z.isFinite ||
            !box.min.x.isFinite || !box.max.x.isFinite ||
            !box.min.y.isFinite || !box.max.y.isFinite ||
            !box.min.z.isFinite || !box.max.z.isFinite) {
          _natureLoadFailed++;
          _recordPrototypeDiagnostic(
            'GLB ERROR $path | invalid bounds min=${box.min} max=${box.max}',
          );
          return;
        }

        final holder = three.Group();
        // Never reparent or reposition the cached template. The template's
        // Uint32 indices were normalized once before caching; clone(true)
        // now shares the geometry/material resources safely.
        final scene = template.clone(true);
        scene.position.set(
          -center.x,
          baseAligned ? -box.min.y : -center.y,
          -center.z,
        );
        holder.add(scene);
        holder.position.set(x, y, z);
        holder.rotation.set(tiltX, spin, tiltZ);
        holder.scale.set(scale, scale, scale);
        if (animateFloat) {
          final halfWidth = (box.max.x - box.min.x) / 2;
          final halfHeight = (box.max.y - box.min.y) / 2;
          final halfDepth = (box.max.z - box.min.z) / 2;
          _addFloatingIslandUnderside(
            holder,
            halfWidth: halfWidth,
            halfHeight: halfHeight,
            halfDepth: halfDepth,
          );
          if (path.contains('floating_moss')) {
            _addFloatingIslandSoftCrown(
              holder,
              halfWidth: halfWidth,
              halfHeight: halfHeight,
              halfDepth: halfDepth,
            );
          } else if (path.contains('floating_meadow')) {
            _addFloatingIslandGroves(
              holder,
              halfWidth: halfWidth,
              halfHeight: halfHeight,
              halfDepth: halfDepth,
            );
          }
        }
        parent.add(holder);
        var meshCount = 0;
        scene.traverse((child) {
          if (child is three.Mesh) meshCount++;
        });
        _natureLoadSucceeded++;
        _recordPrototypeDiagnostic(
          'GLB OK $path | meshes=$meshCount | size=(${(box.max.x-box.min.x).toStringAsFixed(2)},${(box.max.y-box.min.y).toStringAsFixed(2)},${(box.max.z-box.min.z).toStringAsFixed(2)}) | world=($x,$y,$z) scale=$scale',
        );
        if (animateFloat) {
          _floatingIslets.add(holder);
          _floatingIsletSpeeds.add(floatSpeed);
        }
      } catch (error, stackTrace) {
        _natureLoadFailed++;
        _recordPrototypeDiagnostic(
          'GLB ERROR $path | ${error.runtimeType}: $error\n$stackTrace',
        );
      }
    });
    if (useSecondary) {
      _natureGlbQueueSecondary = scheduled;
    } else {
      _natureGlbQueuePrimary = scheduled;
    }
  }

  /// حلقة أرخبيل تحيط بأفق الجزيرة من الجهات المختلفة.
  ///
  /// ست قطع ديكورية مستقلة، خارج قائمة النقر والحفظ وحدّ الغراس. مواضعها
  /// موزعة حول الجزيرة بدل حشرها في الفراغ الأيسر القديم، وتتمايل ببطء شديد.
  void _buildNaturePackIslands(three.Group parent) {
    // B5/B7: calibrated size and depth. B10: shared, testable projection.
    const islets = <({
      String path,
      double nx,
      double ny,
      double depthFactor,
      double scale,
      double tiltX,
      double tiltZ,
      double spin,
      double speed,
    })>[
      // ارتفاعات متباعدة وغير متساوية: جزيرة منخفضة يسارًا، كتفان جانبيان،
      // ثلاث جزر خلفية على مستويات مختلفة بدل صف أفقي أو قوس منتظم.
      (path: 'assets/3d/floating_moss_1.glb', nx: -0.78, ny: 0.16, depthFactor: 1.12, scale: 0.62, tiltX: 0.05, tiltZ: -0.10, spin: 0.7, speed: 0.00042),
      (path: 'assets/3d/floating_meadow_1.glb', nx: 0.78, ny: 0.61, depthFactor: 1.16, scale: 0.66, tiltX: -0.10, tiltZ: 0.07, spin: 1.9, speed: 0.00034),
      (path: 'assets/3d/floating_moss_2.glb', nx: -0.48, ny: 0.91, depthFactor: 1.24, scale: 0.58, tiltX: 0.08, tiltZ: 0.06, spin: 2.6, speed: 0.00048),
      (path: 'assets/3d/floating_moss_1.glb', nx: 0.48, ny: 0.34, depthFactor: 1.20, scale: 0.60, tiltX: -0.06, tiltZ: 0.11, spin: 0.2, speed: 0.00036),
      (path: 'assets/3d/floating_meadow_1.glb', nx: 0.00, ny: 0.73, depthFactor: 1.28, scale: 0.68, tiltX: 0.09, tiltZ: -0.08, spin: 2.2, speed: 0.00044),
      (path: 'assets/3d/floating_moss_2.glb', nx: -0.92, ny: -0.08, depthFactor: 1.10, scale: 0.56, tiltX: 0.11, tiltZ: -0.06, spin: 1.7, speed: 0.00040),
    ];

    final aspect = ArchipelagoLayout.aspectRatio(_width, _height);
    final fov = ArchipelagoLayout.verticalFov(aspect);
    final projected = ArchipelagoLayout.project(
      camera: (_camera.position.x, _camera.position.y, _camera.position.z),
      target: (_controls.target.x, _controls.target.y, _controls.target.z),
      width: _width,
      height: _height,
      homeDistance: _prototypeHomeDistance,
      spots: islets.map((spot) => (
        nx: spot.nx,
        ny: spot.ny,
        depthFactor: spot.depthFactor,
      )).toList(growable: false),
    );

    _floatingIslets.clear();
    _floatingIsletSpeeds.clear();
    _floatingIsletDetailMeshes = 0;
    _recordPrototypeDiagnostic(
      'ARCHIPELAGO layout | aspect=${aspect.toStringAsFixed(3)} '
      'cameraDistance=${_prototypeHomeDistance.toStringAsFixed(1)} '
      'depthBands=1.10..1.28 side-and-back layout fov=$fov anchors=${projected.length}',
    );

    for (var i = 0; i < islets.length; i++) {
      final spot = islets[i];
      final point = projected[i];
      _recordPrototypeDiagnostic(
        'ARCHIPELAGO layer | depth=${point.depth.toStringAsFixed(1)} '
        'factor=${spot.depthFactor.toStringAsFixed(2)} '
        'scale=${spot.scale.toStringAsFixed(2)} '
        'screen=(${point.screenX.toStringAsFixed(2)},${point.screenY.toStringAsFixed(2)})',
      );
      _placeNatureModel(
        parent: parent,
        path: spot.path,
        x: point.x,
        y: point.y,
        z: point.z,
        scale: spot.scale,
        tiltX: spot.tiltX,
        tiltZ: spot.tiltZ,
        spin: spot.spin,
        animateFloat: true,
        floatSpeed: spot.speed,
      );
    }
  }

  /// يحمّل خامات الأرض التي ما زالت تبنيها الشيفرة.
  ///
  /// مرج الجزيرة وبلاطاته وبحيراته تأتي بخاماتها داخل ملفات الـGLB، فلم يبقَ
  /// هنا إلا **جرف الجزيرة** (قشرة الصخر تحت المرج) و**كومة التراب** التي تضعها
  /// نماذج الشجر الإجرائية تحت جذعها.
  Future<void> _loadGroundTextures() async {
    if (_groundTexturesRequested) return;
    _groundTexturesRequested = true;

    final groundMaps = await Future.wait([
      loadGroundTexture(kGroundSpotTexture, mirrored: true),
      loadGroundTexture(kCliffRockTexture),
    ]);
    final mounds = groundMaps[0];
    final cliff = groundMaps[1];

    if (!mounted) return;

    if (mounds != null) {
      _moundMat
        ?..map = mounds
        ..needsUpdate = true;
    }
    if (cliff != null) {
      // لا تفتيح هنا: الخامة نفسها باردة عمدًا (متوسط ٩٨،١٠٥،١٢٥) كي تخرج
      // رمادية دافئة تحت شمس 0xFFE082 بدل جدار أصفر.
      _cliffMat
        ?..map = cliff
        ..needsUpdate = true;
    }

    _recordPrototypeDiagnostic(
      'GROUND TEXTURE LOAD | grass=procedural-ready '
      'mounds=${mounds == null ? "failed" : "ready"} '
      'cliff=${cliff == null ? "failed" : "ready"} '
      'meadowMaterial=${_proceduralMeadowMaterial == null ? "deferred" : "bound"}',
    );
    debugPrint('🌿 ground textures ready');
  }

  /// Reference-derived meadow vegetation: curved three-segment blades,
  /// deterministic placement, protected-surface masks and GPU instancing.
  three.BufferGeometry _buildCurvedMeadowBladeGeometry() {
    const widths = <double>[0.046, 0.039, 0.023, 0.0015];
    const heights = <double>[0.0, 0.16, 0.32, 0.48];
    const bends = <double>[0.0, 0.008, 0.034, 0.078];
    final positions = <double>[];
    final indices = <int>[];
    for (var row = 0; row < 4; row++) {
      positions.addAll([
        -widths[row], heights[row], bends[row],
         widths[row], heights[row], bends[row],
      ]);
      if (row == 0) continue;
      final a = (row - 1) * 2;
      final b = row * 2;
      indices.addAll([a, b, a + 1, a + 1, b, b + 1]);
    }
    final geometry = three.BufferGeometry()
      ..setAttribute(
        'position',
        three.Float32BufferAttribute(Float32Array.from(positions), 3),
      )
      ..setIndex(indices)
      ..computeVertexNormals();
    return geometry;
  }

  void _buildMeadowFlora() {
    final plan = generateMeadowGrassPlan(
      seed: 0x50454C49,
      // Increase the sparse 900-tuft pass while retaining a single instanced
      // draw call and staying far below the reference project's 120k blades.
      targetTufts: 1500,
      bladesPerTuft: 3,
      minX: _kPlantMinX,
      maxX: _kPlantMaxX,
      minZ: _kPlantMinZ,
      maxZ: _kPlantMaxZ,
      // Grass belongs to meadow faces only; keep the imported path clear.
      isPlantable: (x, z) {
        if (!_isPlantable(x, z)) return false;
        return _groundSurface?.sampleAt(x, z)?.kind ==
            MainIslandGroundKind.meadow;
      },
      sampleGround: _sampleMainIslandGround,
      isExcluded: (x, z) {
        final px = (x - _kPlateauX) / _kPavingRadiusX;
        final pz = (z - _kPlateauZ) / _kPavingRadiusZ;
        return px * px + pz * pz < 1.06;
      },
    );
    if (plan.blades.isEmpty) {
      _recordPrototypeDiagnostic(
        'REFERENCE GRASS | placements=0 attempts=${plan.attempts}',
      );
      return;
    }

    final bladeGeometry = _buildCurvedMeadowBladeGeometry();
    final bladeMaterial = three.MeshPhongMaterial({
      'color': 0xFFFFFF,
      'emissive': 0x101D0B,
      'shininess': 8,
      'side': three.DoubleSide,
      'flatShading': false,
    });
    final grass = three.InstancedMesh(
      bladeGeometry,
      bladeMaterial,
      plan.blades.length,
    )..name = 'jannati_reference_curved_grass';
    const grassPalette = <int>[
      0x356B32, 0x467F36, 0x568B3D, 0x6D9E4B, 0x83A956,
    ];
    final matrix = three.Matrix4();
    for (var i = 0; i < plan.blades.length; i++) {
      final blade = plan.blades[i];
      final rotation = three.Euler(
        blade.tiltX, blade.yaw, blade.tiltZ, 'YXZ',
      );
      final quaternion = three.Quaternion()..setFromEuler(rotation);
      matrix.compose(
        three.Vector3(blade.x, blade.y, blade.z),
        quaternion,
        three.Vector3(blade.width, blade.height, 1.0),
      );
      grass.setMatrixAt(i, matrix);
      final paletteIndex = (blade.tone * grassPalette.length)
          .floor().clamp(0, grassPalette.length - 1);
      final tint = three.Color()..setHex(grassPalette[paletteIndex]);
      grass.setColorAt(i, tint);
    }
    grass.instanceMatrix!.needsUpdate = true;
    grass.instanceColor?.needsUpdate = true;
    _scene.add(grass);

    // Retain small flower accents, but batch them into one instanced draw.
    final flowerCount = plan.tufts ~/ 20;
    if (flowerCount > 0) {
      final flowerGeometry = three.SphereGeometry(0.12, 5, 4);
      final flowerMaterial = three.MeshPhongMaterial({
        'color': 0xFFFFFF,
        'emissive': 0x241B12,
        'shininess': 16,
      });
      final flowers = three.InstancedMesh(
        flowerGeometry, flowerMaterial, flowerCount,
      )..name = 'jannati_reference_meadow_blooms';
      const flowerPalette = <int>[0xF4F0D7, 0xE7AFC0, 0xF0D98A];
      for (var i = 0; i < flowerCount; i++) {
        final blade = plan.blades[i * 20 * 3];
        matrix.compose(
          three.Vector3(blade.x, blade.y + 0.39, blade.z),
          three.Quaternion(),
          three.Vector3(0.78, 0.78, 0.78),
        );
        flowers.setMatrixAt(i, matrix);
        final tint = three.Color()..setHex(flowerPalette[i % flowerPalette.length]);
        flowers.setColorAt(i, tint);
      }
      flowers.instanceMatrix!.needsUpdate = true;
      flowers.instanceColor?.needsUpdate = true;
      _scene.add(flowers);
    }

    _recordPrototypeDiagnostic(
      'REFERENCE GRASS | source=Pelican-instancing '
      'tufts=${plan.tufts} blades=${plan.blades.length} '
      'drawMeshes=${flowerCount > 0 ? 2 : 1} attempts=${plan.attempts} '
      'masked=lake,mountain,river,plateau,path-surface',
    );
  }

  /// Broad-leaf groundcover gives the main island a layered garden scale.
  /// Positions avoid lakes, mountain feet, the celestial river, the palace
  /// court, and the trunks already placed by the nature pack.
  void _buildMeadowUnderstory() {
    final leafGeometry = three.DodecahedronGeometry(0.78, 0);
    final bloomGeometry = three.SphereGeometry(0.15, 6, 4);
    final leafMaterials = <three.MeshPhongMaterial>[
      three.MeshPhongMaterial({
        "color": 0x477D3D,
        "emissive": 0x10210B,
        "shininess": 5,
        "flatShading": true,
      }),
      three.MeshPhongMaterial({
        "color": 0x5C9148,
        "emissive": 0x14240C,
        "shininess": 5,
        "flatShading": true,
      }),
      three.MeshPhongMaterial({
        "color": 0x79A852,
        "emissive": 0x17270C,
        "shininess": 5,
        "flatShading": true,
      }),
    ];
    final bloomMaterials = <three.MeshBasicMaterial>[
      three.MeshBasicMaterial({"color": 0xF0D98A}),
      three.MeshBasicMaterial({"color": 0xE7AFC0}),
      three.MeshBasicMaterial({"color": 0xF4F0D7}),
    ];
    final occupied = <(double, double)>[];
    var placed = 0;
    var attempts = 0;

    while (placed < MainIslandStyle.understoryClusterTarget &&
        attempts < MainIslandStyle.understoryAttemptLimit) {
      attempts++;
      final x = _kPlantMinX +
          _rng.nextDouble() * (_kPlantMaxX - _kPlantMinX);
      final z = _kPlantMinZ +
          _rng.nextDouble() * (_kPlantMaxZ - _kPlantMinZ);
      if (!_isPlantable(x, z)) continue;

      final plateauX = (x - _kPlateauX) / _kPavingRadiusX;
      final plateauZ = (z - _kPlateauZ) / _kPavingRadiusZ;
      if (plateauX * plateauX + plateauZ * plateauZ < 1.55) continue;

      var tooClose = false;
      for (final point in occupied) {
        final dx = x - point.$1;
        final dz = z - point.$2;
        if (dx * dx + dz * dz <
            MainIslandStyle.understorySpacing *
                MainIslandStyle.understorySpacing) {
          tooClose = true;
          break;
        }
      }
      if (tooClose) continue;

      // Keep a clean collar around existing birch and tree trunks.
      for (final row in kNatureInstances) {
        final meshIndex = row[0].toInt();
        if (meshIndex != 0 && meshIndex != 1 &&
            meshIndex != 15 && meshIndex != 16) {
          continue;
        }
        final dx = x - row[13];
        final dz = z - row[15];
        if (dx * dx + dz * dz <
            MainIslandStyle.understoryTreeClearance *
                MainIslandStyle.understoryTreeClearance) {
          tooClose = true;
          break;
        }
      }
      if (tooClose) continue;

      final groundSample = _sampleMainIslandGround(x, z);
      if (groundSample == null || groundSample.kind != MainIslandGroundKind.meadow) continue;
      final groundY = groundSample.height;
      final cluster = three.Group()
        ..name = 'main_island_understory_$placed'
        ..position.set(x, groundY + 0.12, z);
      _alignObjectToGroundNormal(cluster, groundSample);
      const leaves = <({double x, double y, double z, double sx, double sy, double sz})>[
        (x: -0.48, y: 0.28, z: 0.10, sx: 0.78, sy: 0.68, sz: 0.72),
        (x: 0.45, y: 0.34, z: -0.16, sx: 0.86, sy: 0.72, sz: 0.78),
        (x: 0.02, y: 0.56, z: 0.48, sx: 0.72, sy: 0.66, sz: 0.70),
      ];
      for (var leaf = 0; leaf < leaves.length; leaf++) {
        final spot = leaves[leaf];
        cluster.add(three.Mesh(
          leafGeometry,
          leafMaterials[(placed + leaf) % leafMaterials.length],
        )
          ..name = 'main_island_understory_leaf_${placed}_$leaf'
          ..position.set(spot.x, spot.y, spot.z)
          ..scale.set(spot.sx, spot.sy, spot.sz));
      }
      if (placed % MainIslandStyle.bloomEveryClusters == 0) {
        cluster.add(three.Mesh(
          bloomGeometry,
          bloomMaterials[(placed ~/ MainIslandStyle.bloomEveryClusters) %
              bloomMaterials.length],
        )
          ..name = 'main_island_understory_bloom_$placed'
          ..position.set(0.08, 0.93, 0.06));
      }
      _scene.add(cluster);
      _groundCoverObjects.add((object: cluster, offset: 0.12));
      occupied.add((x, z));
      placed++;
    }

    _recordPrototypeDiagnostic(
      'MAIN ISLAND undergrowth | clusters=$placed '
      'leaves=${placed * MainIslandStyle.leavesPerCluster} attempts=$attempts',
    );
  }

  void _buildCrystalGeodes() {
    final geodeRockMat = three.MeshPhongMaterial({
      "color": 0x125437,
      "emissive": 0x062416,
      "specular": 0x33B880,
      "shininess": 60,
      "flatShading": true,
    });

    final crystalPurple = three.MeshPhongMaterial({
      "color": 0xBA68C8,
      "emissive": 0x4A148C,
      "specular": 0xFFFFFF,
      "shininess": 100,
    });

    final crystalCyan = three.MeshPhongMaterial({
      "color": 0x80DEEA,
      "emissive": 0x006064,
      "specular": 0xFFFFFF,
      "shininess": 100,
    });

    // أربعة أصداف موزّعة على المرج حول البحيرتين. الموضع الرابع كان (19، 28)
    // داخل هضبة القصور الجديدة، فنُقل إلى غرب البحيرة الشمالية.
    // والأول والرابع كانا على مجرى النهر السماوي، فنُقلا غربًا ٥ وحدات
    // (`kCelestialGeodeShifts`)؛ لا يُحذف أي صدف.
    final geodePositions = [
      three.Vector3(
        kCelestialGeodeShifts[0][2],
        0.2,
        kCelestialGeodeShifts[0][3],
      ),
      three.Vector3(22.0, 0.2, -16.0),
      three.Vector3(-19.0, 0.2, -26.0),
      three.Vector3(
        kCelestialGeodeShifts[1][2],
        0.2,
        kCelestialGeodeShifts[1][3],
      ),
    ];

    for (int g = 0; g < geodePositions.length; g++) {
      final gPos = geodePositions[g];
      final geodeGroup = three.Group();
      geodeGroup.position.copy(gPos);

      final rock = three.Mesh(three.DodecahedronGeometry(2.2), geodeRockMat);
      rock.scale.set(1.4, 0.65, 1.2);
      geodeGroup.add(rock);

      final cMat = g % 2 == 0 ? crystalPurple : crystalCyan;
      for (int c = 0; c < 8; c++) {
        final angle = (c / 8) * three.Math.pi * 2;
        final h = 1.0 + _rng.nextDouble() * 1.1;
        final spike = three.Mesh(three.ConeGeometry(0.25, h, 6), cMat);
        spike.position.set(
          0.55 * sin(angle),
          0.85 + h * 0.45,
          0.55 * cos(angle),
        );
        spike.rotation.z = sin(angle) * 0.35;
        spike.rotation.x = cos(angle) * 0.35;
        geodeGroup.add(spike);
      }

      _scene.add(geodeGroup);
    }
  }

  /// هضبة القصور: موديل الجزيرة العشبية بدل الأسطوانة المسطّحة.
  ///
  /// **بمقاس موحّد واحد** على المحاور الثلاثة. الموديل ١٫٨٨ × ٠٫١٩ × ١٫٣٣
  /// (نسبة ١٫٤١)، فتكبيره بـ`42.9 ÷ 1.88` يعطي ٤٢٫٩ × ٤٫٣٤ × ٣٠٫٤ تلقائيًا:
  /// الشكل كما صُمِّم، والتكستشر لا يُمطّ ولا تتحول حصى الجرف إلى خطوط.
  /// الأسطوانة والقرص العشبي يبقيان شبكة أمان حتى يصل الموديل ثم يُخفيان معًا.
  /// **لا تُستبدل خامتها**: `plateau.jpg` تحمل عشب السطح وجرفه الصخري في أطلس
  /// واحد، واستبدالها بخامة المرج (`ground_spots`) كان يمحو الجرف ويحوّل
  /// الهضبة إلى فطيرة باهتة. تكرار UV ×3 كان لمصلحة تلك الخامة لا لهذا الأطلس.
  Future<void> _buildPlateauModel() {
    const targetWidth = _kPlateauRadiusX * 2;

    return three_jsm.GLTFLoader()
        .loadAsync(_prototypeModelAssetPath(kPlateauModel))
        .timeout(const Duration(seconds: 30))
        .then((gltf) {
          if (_disposed) return;
          final scene = gltf?["scene"];
          if (scene == null) {
            debugPrint('⚠️ plateau scene is null');
            return;
          }
          scene.traverse((child) {
            if (child is three.Mesh) {
              final materials = child.material is List
                  ? child.material as List
                  : [child.material];
              for (final mat in materials) {
                if (mat == null) continue;
                mat.side = three.DoubleSide;
                // الموديل يصل بخريطة معدن، والخامة بلا خريطة بيئة تسودّ.
                mat.metalness = 0.0;
                // الخامة تحمل اللون النهائي بنفسها: العشب فيها مضروب بـ0x2F8A4E
                // (لون المرج) والحجر بقي رمليًا. أي لون هنا يُصوِّر الحجر
                // أخضر — وهو ما كان يمحو الجرف ويجعل الهضبة فطيرة عشب.
                mat.color.setHex(0xFFFFFF);
                mat.emissive?.setHex(0x0E2416);
                mat.needsUpdate = true;
              }
            }
          });
          makeTexturesUploadable(scene);
          // نُبقي خامة `plateau.jpg` كما صُنعت: عشب السطح وجرفه الصخري في
          // أطلس واحد. أي خامة واحدة تُركَّب على المجسّم كله تمحو التمييز
          // وتجعل الجرف طحلبًا باهتًا.

          final box = three.Box3().setFromObject(scene);
          final size = box.getSize(three.Vector3());
          if (size.x.abs() < 0.001 ||
              size.y.abs() < 0.001 ||
              size.z.abs() < 0.001) {
            debugPrint('⚠️ plateau has no volume');
            return;
          }
          // مقياس واحد لكل المحاور: أي فرق بينها يشدّ التكستشر.
          final uniform = targetWidth / size.x.abs();
          scene.scale.set(uniform, uniform, uniform);
          scene.updateMatrixWorld(true);
          final fitted = three.Box3().setFromObject(scene);
          final cx = (fitted.min.x + fitted.max.x) / 2;
          final cz = (fitted.min.z + fitted.max.z) / 2;
          if (!cx.isFinite || !cz.isFinite || !fitted.min.y.isFinite) return;
          scene.position.set(_kPlateauX - cx, -fitted.min.y, _kPlateauZ - cz);
          _scene.add(scene);

          // الشبكة الاحتياطية تنسحب الآن. القرص العشبي كان يغطي الأسطوانة
          // المصمتة؛ سطح الموديل عشبي أصلًا، فإبقاؤه يعني قرصًا يطفو فوق
          // التضاريس أو يتقاطع معها.
          _plateauBluffMesh?.visible = false;
          _plateauTopMesh?.visible = false;
          debugPrint('🏔️ plateau model added');
        })
        .catchError((Object e) {
          debugPrint('⚠️ plateau model failed: $e');
        });
  }

  /// رصف فناء الهضبة: بلاط حجري من حزمة الطبيعة حول مركزها.
  ///
  /// البلاطة الأصلية ~٠٫٥ × ٠٫٠٧ × ٠٫٤٤ متر (بلاطة حديقة صغيرة)، فتُكبَّر ×٣٫٩
  /// لتصير ~١٫٩٥ × ١٫٧٢ مع سماكة ٠٫٢. الشبكة ١٦×١٣ بخطوة ٢٫٠ × ١٫٧٩ تترك
  /// **مفصل ٠٫٠٥** بين البلاطات: المفصل ٠٫٣ جرّب أولًا فقرأ الفناء شبكةً خضراء
  /// مخطّطة (العشب يخترق كل صف)، والملاط الرقيق يجعل السطح حجرًا متصلًا.
  /// القناع البيضاوي ٧٫٢ × ٤٫٧ **أصغر** من نصف شبكة ١٥ × ١٠٫٧، وإلا قصّ الأركان
  /// فقط فخرج الفناء مستطيلًا؛ بهذه النسبة يصير بيضاويًا حقيقيًا ١٤٫٤ × ٩٫٤
  /// (٤٨٪ من عرض الهضبة) بـ**٢٨ بلاطة**؛ يقلّ ازدحام الحجر وتظهر حافة العشب حوله.
  ///
  /// **ارتفاع القاعدة ٢٫٧٦ لا ٢٫٨٥**: سطح موديل الهضبة (المقاس من ملفه)
  /// ٢٫٧٥–٢٫٩٧ في نطاق نصف القطر هذا. البلاطة بسماكة ٠٫١٧ وقاعدة على ٢٫٧٦
  /// تُدفن جزئيًا عند أعلى التموجات وتكاد تلامس العشب عند أخفضها، فلا فراغ
  /// ظاهر تحتها ولا تختفي كليًا.
  ///
  /// القوالب الأربعة تُحمَّل مرة واحدة ثم تُنسخ: البلاطة ٦٨ مثلثًا فقط، والنسخ
  /// يشترك في المواد والخامات (لا خامات أصلًا هنا) فلا يكلّف ذاكرة تُذكر.
  Future<void> _buildPlateauPaving(three.Group parent) async {
    const paths = [
      'assets/3d/floor_tile_1.glb',
      'assets/3d/floor_tile_2.glb',
      'assets/3d/floor_tile_3.glb',
      'assets/3d/floor_tile_4.glb',
    ];
    // **اللون أزرق-رمادي في الملف ليخرج حجرًا رماديًا على الشاشة.** شمس الظهيرة
    // 0xFFE082 مع محيط أخضر 0x4A6B56 تعطي للأوجه العلوية ‎(B/R ≈ 0.6)، فأي
    // رمادي متعادل هنا يصل أصفر رمليًا — وهذا ما حدث فعلًا: 0x9A968C ظهر
    // «كسكسي» على المرج. القناة الزرقاء مرفوعة لتعويض النقص، ونفس الحيلة
    // مستخدمة في river_water (٥٣،٩١،١٢٣) وgrass_rocks.
    const shades = [0x9298C4, 0x8A90BB, 0x9AA0CB, 0x848AB5];

    final templates = <three.Object3D>[];
    for (var i = 0; i < paths.length; i++) {
      try {
        final gltf = await three_jsm.GLTFLoader()
            .loadAsync(_prototypeModelAssetPath(paths[i]))
            .timeout(const Duration(seconds: 30));
        if (_disposed) return;
        final scene = gltf?['scene'];
        if (scene == null) continue;

        final shade = shades[i % shades.length];
        scene.traverse((child) {
          if (child is! three.Mesh) return;
          final materials = child.material is List
              ? child.material as List
              : [child.material];
          for (final mat in materials) {
            if (mat == null) continue;
            mat.side = three.DoubleSide;
            mat.metalness = 0.0;
            mat.color.setHex(shade);
            // نفس الوهج المحايد الذي تأخذه موديلات الحزمة، وإلا بدت البلاطة
            // داكنة بجانب الجزر الطافية.
            mat.emissive?.setHex(0x0C0C0C);
            mat.needsUpdate = true;
          }
        });
        makeModelCloneable(scene);
        templates.add(scene);
      } catch (e) {
        debugPrint('⚠️ paving tile failed: ${paths[i]} $e');
      }
    }
    if (_disposed || templates.isEmpty) return;

    const stepX = 2.0;
    const stepZ = 1.79;
    const cols = 16;
    const rows = 13;
    // القاعدة على سطح الهضبة المسطّح كما قيس من `plateau.glb`.
    const baseY = _kPlateauHeight - 0.09;
    const tileScale = 3.9;

    for (var row = 0; row < rows; row++) {
      final dz = (row - (rows - 1) / 2) * stepZ;
      for (var col = 0; col < cols; col++) {
        final dx = (col - (cols - 1) / 2) * stepX;
        // **القناع أصغر بكثير من الشبكة** (١١٫٥×٧٫٥ مقابل ١٥×١٠٫٧): أي قناع
        // قريب من نصف الشبكة يقصّ الأركان فقط فيخرج الفناء مستطيلًا — جرّبنا
        // ١٠٫٤×٨ على شبكة ٨٫٣×٥٫٩ فظهر بلاطة مستطيلة. هنا تُقصّ الأعمدة
        // والصفوف الطرفية كلها فيصير القوس بيضاويًا حقيقيًا.
        final nx = dx / _kPavingRadiusX;
        final nz = dz / _kPavingRadiusZ;
        if (nx * nx + nz * nz > 1.0) continue;

        // النوع عشوائي لا بالتناوب: التناوب المنتظم ١-٢-٣-٤ يرسم رقعة
        // شطرنج مرئية من بعيد، والعشوائية تذيب الفروق في نسج حجري طبيعي.
        final template = templates[_rng.nextInt(templates.length)];
        three.Object3D tile;
        try {
          tile = template.clone(true);
        } catch (e) {
          debugPrint('⚠️ paving clone failed: $e');
          continue;
        }

        // حاوية مستقلة: الجذر المنسوخ قد يحمل تحويلات المُصدِّر، فلا نكتب
        // الدوران/القياس عليه مباشرة.
        final holder = three.Group();
        holder.add(tile);
        holder.position.set(_kPlateauX + dx, baseY, _kPlateauZ + dz);
        // **لا دوران ٩٠°**: البلاطة ١٫٩٥ × ١٫٧٢ في خانة ٢٫٠ × ١٫٧٩، فإدارتها
        // تجعل ضلعها الطويل يتجاوز الخانة فيتراكب مع جارتها — وتراكب السطوح
        // المتساوية يُنتج وميض Z-fighting. الميل البسيط وحده يكسر الهندسة.
        holder.rotation.y = (_rng.nextDouble() - 0.5) * 0.04;
        // المحور الرأسي ٠٫٧: سماكة ٠٫٢ بدل ٠٫٢٨، فتبقى البلاطة قريبة من
        // العشب لا مرتفعة عنه.
        holder.scale.set(tileScale, tileScale * 0.7, tileScale);
        parent.add(holder);
      }
    }
  }

  Future<void> _buildStoneBridge() {
    // جسر حجري يعبر البحيرة الوسطى. الماء دائرة نصف قطرها ١٤٫٧٥ وشاطئها
    // ١٧٫١٥، فـ١٦٫٩ يمدّ الموديل (١٫٨٩٧ طولًا) إلى ٣٢ وحدة ويغرس طرفيه في
    // الشاطئين. **الطول لا يُصغَّر**: أي قيمة أقل تترك الجسر معلّقًا فوق الماء.
    // التصغير في العرض والارتفاع وحدهما (٨٫٩ → ٨٫٠ و١٠٫٢ → ٨٫٨)، فيصير
    // أنحف وأخفض ويترك مساحة أكبر للمرج حول البحيرة.
    const scaleX = 16.9; // 1.897 × 16.9 ≈ 32 طولًا
    const scaleY = 8.8; // 0.520 × 8.8 ≈ 4.58 ارتفاعًا
    const scaleZ = 8.0; // 1.126 × 8.0 ≈ 9.0 عرضًا

    return three_jsm.GLTFLoader()
        .loadAsync(_prototypeModelAssetPath(kBridgeModel))
        .timeout(const Duration(seconds: 30))
        .then((gltf) {
          if (_disposed) return;
          final scene = gltf?["scene"];
          if (scene == null) {
            debugPrint('⚠️ bridge scene is null');
            return;
          }
          scene.traverse((child) {
            if (child is three.Mesh) {
              final materials = child.material is List
                  ? child.material as List
                  : [child.material];
              for (final mat in materials) {
                if (mat == null) continue;
                mat.side = three.DoubleSide;
                // الخامة المرسومة تحمل الظل والعمق، فلا تحتاج خريطة نواظم ولا
                // معدنًا — والمعدن بلا خريطة بيئة يسودّ.
                mat.metalness = 0.0;
                mat.needsUpdate = true;
              }
            }
          });
          makeTexturesUploadable(scene);

          scene.scale.set(scaleX, scaleY, scaleZ);
          // المركز عند ١٫٥٤: القاع ١٫٥٤ − ٢٫٢٩ = −٠٫٧٥، أي مستوى الماء
          // (kNatureWaterY = −٠٫٧٥) بالضبط، والسطح ٣٫٨٣ فوقه بقوس ظاهر.
          final lake = _centralLake;
          scene.position.set(lake[0], 1.54, lake[1]);
          _scene.add(scene);
          debugPrint('🌉 bridge model added');
        })
        .catchError((Object e) {
          debugPrint('⚠️ bridge model failed: $e');
          if (!_disposed) _buildFallbackBridge();
        });
  }

  /// نسخة الصندوق القديمة تبقى كخطة بديلة إن فشل الموديل في التحميل، حتى لا
  /// يختفي المعبر من المشهد كله بسبب ملف واحد.
  void _buildFallbackBridge() {
    final bridgeGroup = three.Group();
    final lake = _centralLake;
    bridgeGroup.position.set(lake[0], 0, lake[1]);

    final marbleMat = three.MeshPhongMaterial({
      "color": 0xA79B7E,
      "emissive": 0x0C0A06,
      "specular": 0x7A7462,
      "shininess": 16,
      "flatShading": true,
    });

    // Arch Deck
    final arch = three.Mesh(three.BoxGeometry(32, 1.2, 7.5), marbleMat);
    arch.position.set(0, 1.6, 0);
    bridgeGroup.add(arch);

    // Ramps
    final leftRamp = three.Mesh(three.BoxGeometry(10, 0.9, 7.5), marbleMat);
    leftRamp.position.set(-15.5, 0.7, 0);
    leftRamp.rotation.z = 0.16;
    bridgeGroup.add(leftRamp);

    final rightRamp = three.Mesh(three.BoxGeometry(10, 0.9, 7.5), marbleMat);
    rightRamp.position.set(15.5, 0.7, 0);
    rightRamp.rotation.z = -0.16;
    bridgeGroup.add(rightRamp);

    _scene.add(bridgeGroup);
  }

  /// زنابق الماء على سطح البحيرتين، لا في مجرى نهر.
  ///
  /// داخل ٧٢٪ من نصف قطر الماء: ما يقرب من الحافة يطفو فوق الشاطئ المرتفع
  /// (~١٫٢ فوق المرج) فيبدو معلّقًا في الهواء.
  void _buildWaterLilies() {
    final padMat = three.MeshPhongMaterial({
      "color": 0x2E7D32,
      "shininess": 40,
    });
    final lotusWhite = three.MeshPhongMaterial({
      "color": 0xFFFFFF,
      "emissive": 0xF48FB1,
      "shininess": 90,
    });

    for (final lake in kNatureLakes) {
      for (int i = 0; i < 10; i++) {
        final r = lake[2] * 0.72 * sqrt(_rng.nextDouble());
        final a = _rng.nextDouble() * pi * 2;
        final x = lake[0] + r * cos(a);
        final z = lake[1] + r * sin(a);

        final lilyGroup = three.Group();
        lilyGroup.position.set(x, kNatureWaterY + 0.03, z);

        final pad = three.Mesh(
          three.CylinderGeometry(1.2, 1.2, 0.06, 8),
          padMat,
        );
        lilyGroup.add(pad);

        final lotus = three.Mesh(three.ConeGeometry(0.5, 0.65, 6), lotusWhite);
        lotus.position.y = 0.35;
        lilyGroup.add(lotus);

        _scene.add(lilyGroup);
      }
    }
  }

  /// يبني النهر السماوي ويسجّله في الحاجب. الشبكات في `celestial_river.dart`
  /// والأرقام كلها في `celestial_river_route.dart`، فلا موضع مكتوب هنا.
  Future<void> _buildCelestialRiver() async {
    _recordPrototypeDiagnostic('HYDROLOGY BUILD START | terrainCore=ready');
    final core = _mainIslandTerrainCore;
    _recordPrototypeDiagnostic(
      'TERRAIN CORE READY | buildMs=${core.constructionMilliseconds} '
      'vertices=${core.mesh.vertexCount} triangles=${core.mesh.triangleCount}',
    );
    final hydrology = JannatiHydrologyProfile(
      terrain: core,
      field: _mainIslandHydrologyField,
    );
    final auditWatch = Stopwatch()..start();
    final audit = hydrology.auditSummary();
    auditWatch.stop();
    _recordPrototypeDiagnostic(
      '$audit | hydrology=carved-into-terrain-core '
      'auditMs=${auditWatch.elapsedMilliseconds}',
    );
    final river = await CelestialRiver.build(hydrology: hydrology);
    if (_disposed) return;
    _celestialRiver = river;
    _recordPrototypeDiagnostic('RIVER SHADER READY | animated-liquid-material=created');
    final lakeLiquidMaterial = river.createLakeSurfaceMaterial(opacity: 0.86);
    _natureLakeWaterMaterial = lakeLiquidMaterial;
    for (final mesh in _natureLakeWaterMeshes) {
      mesh.material = lakeLiquidMaterial;
    }
    _recordPrototypeDiagnostic(
      '${river.waterSurfaceAudit} | liquidMaterial=animated-shader',
    );
    _recordPrototypeDiagnostic(
      'LIQUID SURFACE | river=animated-shader '
      'lakeMeshes=${_natureLakeWaterMeshes.length} '
      'lake=shared-animated-shader opacity=0.86',
    );
    _scene.add(river.group);
  }

  // =========================================================================
  // 🍃 4. FLUTTERING WIND LEAVES & BIRDS & FIREFLIES
  // =========================================================================

  void _buildLightParticlesAndWildlife() {
    // 1. Floating Golden Fireflies
    _particlesGroup.clear();
    _scene.add(_particlesGroup);
    _particleInitialY.clear();
    _particleSpeeds.clear();

    final particleGeo = three.SphereGeometry(0.2, 4, 4);
    final particleMat = three.MeshBasicMaterial({"color": 0xFFF59D});

    for (int i = 0; i < 80; i++) {
      final pMesh = three.Mesh(particleGeo, particleMat);
      final x = (_rng.nextDouble() * _kGroundW * 0.7) - (_kGroundW * 0.35);
      final y = 3.0 + _rng.nextDouble() * 24.0;
      final z = (_rng.nextDouble() * _kGroundD * 0.7) - (_kGroundD * 0.35);
      pMesh.position.set(x, y, z);
      _particlesGroup.add(pMesh);
      _particleInitialY.add(y);
      _particleSpeeds.add(0.015 + _rng.nextDouble() * 0.02);
    }

    // 2. Fluttering Falling Wind Leaves & Sakura Petals
    _fallingLeavesGroup.clear();
    _leafVelocities.clear();
    _scene.add(_fallingLeavesGroup);

    final leafMatPink = three.MeshBasicMaterial({
      "color": 0xF8BBD0,
      "side": three.DoubleSide,
    });
    final leafMatGold = three.MeshBasicMaterial({
      "color": 0xFFD54F,
      "side": three.DoubleSide,
    });
    final leafMatGreen = three.MeshBasicMaterial({
      "color": 0x81C784,
      "side": three.DoubleSide,
    });

    final leafGeo = three.PlaneGeometry(0.45, 0.3);

    for (int l = 0; l < 45; l++) {
      final mat = (l % 3 == 0)
          ? leafMatPink
          : (l % 3 == 1 ? leafMatGold : leafMatGreen);
      final leaf = three.Mesh(leafGeo, mat);
      final lx = (_rng.nextDouble() * _kGroundW * 0.6) - (_kGroundW * 0.3);
      final ly = 2.0 + _rng.nextDouble() * 26.0;
      final lz = (_rng.nextDouble() * _kGroundD * 0.6) - (_kGroundD * 0.3);
      leaf.position.set(lx, ly, lz);
      leaf.rotation.set(
        _rng.nextDouble() * 3,
        _rng.nextDouble() * 3,
        _rng.nextDouble() * 3,
      );
      _fallingLeavesGroup.add(leaf);
      _leafVelocities.add(
        three.Vector3(
          0.04 + _rng.nextDouble() * 0.03, // Drift with wind along +X
          -0.015 - _rng.nextDouble() * 0.02, // Gentle downward glide
          0.03 + _rng.nextDouble() * 0.02, // Drift along +Z
        ),
      );
    }

    // 3. White Doves Flying
    _birdsGroup.clear();
    final doveMat = three.MeshBasicMaterial({
      "color": 0xFFFFFF,
      "side": three.DoubleSide,
    });
    for (int b = 0; b < 5; b++) {
      final bird = three.Group();
      bird.position.set(-45 + b * 20.0, 42.0 + (b % 3) * 5.0, -35.0 + b * 14.0);

      final w1 = three.Mesh(three.PlaneGeometry(1.3, 0.5), doveMat);
      w1.position.set(0.55, 0, 0);
      bird.add(w1);

      final w2 = three.Mesh(three.PlaneGeometry(1.3, 0.5), doveMat);
      w2.position.set(-0.55, 0, 0);
      bird.add(w2);

      _birdsGroup.add(bird);
    }
    _scene.add(_birdsGroup);
  }

  // =========================================================================
  // 🏛️ 5. DISTINCT ARCHITECTURE & VISUAL PROGRESSION (TIERS 1 TO 5)
  // =========================================================================

  three.Object3D _buildProceduralPalm({int tier = 1}) {
    final group = three.Group();
    final isGoldTier = tier >= 5;

    final segmentCount = tier == 1 ? 4 : (tier == 2 ? 5 : (tier == 3 ? 6 : 8));
    final trunkColor = isGoldTier ? 0xFFD700 : 0x795548;

    for (int s = 0; s < segmentCount; s++) {
      final topR = 0.44 - s * 0.035;
      final botR = 0.50 - s * 0.03;
      final mat = three.MeshPhongMaterial({
        "color": isGoldTier ? 0xFFD700 : (s % 2 == 0 ? 0x8D6E63 : trunkColor),
        "emissive": isGoldTier ? 0x665200 : 0x000000,
        "shininess": isGoldTier ? 90 : 15,
        "flatShading": true,
      });
      final segment = three.Mesh(
        three.CylinderGeometry(topR, botR, 1.0, 10),
        mat,
      );
      segment.position.set(
        sin(s * 0.12) * 0.25,
        0.5 + s * 0.95,
        cos(s * 0.08) * 0.1,
      );
      segment.rotation.z = -s * 0.03;
      group.add(segment);
    }

    final topY = segmentCount * 0.95 + 0.2;

    if (tier >= 2) {
      final dateMat = three.MeshPhongMaterial({
        "color": isGoldTier ? 0xFFEA00 : 0xE65100,
        "emissive": isGoldTier ? 0x775500 : 0x4E2700,
        "shininess": 60,
      });
      final bunchCount = tier == 2 ? 3 : (tier == 3 ? 5 : 7);
      for (int d = 0; d < bunchCount; d++) {
        final a = (d / bunchCount) * three.Math.pi * 2;
        for (int b = 0; b < (tier >= 4 ? 4 : 2); b++) {
          final date = three.Mesh(three.SphereGeometry(0.14, 6, 6), dateMat);
          date.position.set(0.65 * sin(a), topY - 0.4 - b * 0.2, 0.65 * cos(a));
          group.add(date);
        }
      }
    }

    final frondColorDark = isGoldTier ? 0xFFD700 : 0x1B5E20;
    final frondColorLight = isGoldTier ? 0xFFEB3B : 0x388E3C;
    final frondDark = three.MeshPhongMaterial({
      "color": frondColorDark,
      "shininess": 30,
      "side": three.DoubleSide,
      "flatShading": true,
    });
    final frondLight = three.MeshPhongMaterial({
      "color": frondColorLight,
      "shininess": 35,
      "side": three.DoubleSide,
      "flatShading": true,
    });

    final layers = tier == 1 ? 1 : 2;
    final frondLen = tier == 1
        ? 3.0
        : (tier == 2 ? 3.8 : (tier == 3 ? 4.5 : 5.4));
    final frondCount = tier == 1 ? 5 : (tier == 2 ? 7 : (tier == 3 ? 10 : 14));

    for (int l = 0; l < layers; l++) {
      final count = l == 0 ? frondCount : (frondCount * 0.6).toInt();
      final mat = l == 0 ? frondDark : frondLight;
      final yBase = topY + (l * 0.3);
      for (int i = 0; i < count; i++) {
        final angle = (i / count) * three.Math.pi * 2 + l * 0.3;
        final frond = three.Mesh(three.ConeGeometry(0.85, frondLen, 5), mat);
        frond.position.set(
          (frondLen * 0.38) * sin(angle),
          yBase - 0.5,
          (frondLen * 0.38) * cos(angle),
        );
        frond.rotation.z = 0.68;
        frond.rotation.y = -angle + three.Math.pi / 2;
        group.add(frond);
      }
    }

    final s = tier == 1
        ? 0.6
        : (tier == 2 ? 0.75 : (tier == 3 ? 0.9 : (tier == 4 ? 1.05 : 1.2)));
    group.scale.set(s, s, s);
    return group;
  }

  three.Object3D _buildProceduralTree({int tier = 1}) {
    final group = three.Group();
    final isGoldTier = tier >= 5;

    final trunkMat = three.MeshPhongMaterial({
      "color": isGoldTier ? 0xFFD700 : 0x4E342E,
      "emissive": isGoldTier ? 0x554400 : 0x000000,
      "shininess": isGoldTier ? 80 : 15,
      "flatShading": true,
    });
    final trunk = three.Mesh(
      three.CylinderGeometry(0.35, 0.6, 3.4, 10),
      trunkMat,
    );
    trunk.position.y = 1.7;
    group.add(trunk);

    if (tier >= 2) {
      for (int r = 0; r < 4; r++) {
        final angle = (r / 4) * three.Math.pi * 2;
        final root = three.Mesh(
          three.CylinderGeometry(0.12, 0.3, 0.8, 6),
          trunkMat,
        );
        root.position.set(sin(angle) * 0.5, 0.25, cos(angle) * 0.5);
        root.rotation.z = sin(angle) * 0.45;
        root.rotation.x = cos(angle) * 0.45;
        group.add(root);
      }
    }

    final leafColors = isGoldTier
        ? [0xFFD700, 0xFFEB3B, 0xFFF176, 0xFFD700, 0xFFC107]
        : (tier >= 4
              ? [
                  0x2E7D32,
                  0x388E3C,
                  0x43A047,
                  0xF8BBD0,
                  0xF48FB1,
                  0x388E3C,
                  0x2E7D32,
                ]
              : [0x2E7D32, 0x388E3C, 0x43A047, 0x4CAF50, 0x2E7D32]);

    final clusterConfigs = [
      [0.0, 4.8, 0.0, 2.0],
      [1.2, 4.2, 0.7, 1.6],
      [-1.1, 4.3, -0.5, 1.6],
      [0.4, 5.6, -0.3, 1.4],
      [-0.6, 5.1, 0.7, 1.4],
      [0.8, 5.4, -0.6, 1.2],
      [-0.2, 6.1, 0.1, 1.0],
    ];

    final clustersCount = tier == 1 ? 2 : (tier == 2 ? 4 : (tier == 3 ? 5 : 7));

    for (int i = 0; i < clustersCount; i++) {
      final p = clusterConfigs[i % clusterConfigs.length];
      final mat = three.MeshPhongMaterial({
        "color": leafColors[i % leafColors.length],
        "emissive": isGoldTier ? 0x443300 : 0x000000,
        "shininess": isGoldTier ? 80 : 20,
        "flatShading": true,
      });
      final leaf = three.Mesh(three.IcosahedronGeometry(p[3], 1), mat);
      leaf.position.set(p[0], p[1], p[2]);
      leaf.scale.set(1.0, 0.75, 1.0);
      group.add(leaf);
    }

    final s = tier == 1
        ? 0.6
        : (tier == 2 ? 0.75 : (tier == 3 ? 0.9 : (tier == 4 ? 1.05 : 1.2)));
    group.scale.set(s, s, s);
    return group;
  }

  three.Object3D _buildProceduralChest({int tier = 1}) {
    final group = three.Group();
    final isGoldTier = tier >= 5;

    final woodMat = three.MeshPhongMaterial({
      "color": isGoldTier ? 0x8D6E63 : 0x5D4037,
      "shininess": 35,
    });
    final goldMat = three.MeshPhongMaterial({
      "color": 0xFFA000,
      "emissive": 0x6B4B00,
      "shininess": 100,
    });
    final innerMat = three.MeshPhongMaterial({
      "color": 0xFFF9C4,
      "emissive": 0xFFA000,
      "shininess": 60,
    });

    final body = three.Mesh(three.BoxGeometry(1.8, 0.9, 1.2), woodMat);
    body.position.y = 0.45;
    group.add(body);

    final inner = three.Mesh(three.BoxGeometry(1.6, 0.3, 1.0), innerMat);
    inner.position.y = 0.75;
    group.add(inner);

    for (double sx in [-0.55, 0.0, 0.55]) {
      final strap = three.Mesh(three.BoxGeometry(0.08, 0.92, 1.22), goldMat);
      strap.position.set(sx, 0.45, 0);
      group.add(strap);
    }

    final lid = three.Mesh(three.BoxGeometry(1.8, 0.15, 1.2), woodMat);
    lid.position.set(0, 1.0, -0.4);
    lid.rotation.x = -0.5;
    group.add(lid);

    final coinCount = tier * 3;
    for (int c = 0; c < coinCount.clamp(3, 12); c++) {
      final coin = three.Mesh(
        three.CylinderGeometry(0.12, 0.12, 0.04, 8),
        goldMat,
      );
      coin.position.set(
        (_rng.nextDouble() - 0.5) * 1.0,
        0.9 + _rng.nextDouble() * 0.2,
        (_rng.nextDouble() - 0.5) * 0.5,
      );
      coin.rotation.x = _rng.nextDouble();
      coin.rotation.z = _rng.nextDouble();
      group.add(coin);
    }

    final diamond = three.Mesh(
      three.OctahedronGeometry(0.25 + tier * 0.04),
      three.MeshPhongMaterial({
        "color": isGoldTier ? 0xFFD700 : 0x00E5FF,
        "emissive": 0x0097A7,
        "shininess": 100,
      }),
    );
    diamond.position.set(0, 1.2, 0);
    group.add(diamond);

    group.scale.set(0.65, 0.65, 0.65);
    return group;
  }

  three.Object3D _buildProceduralHouse({int tier = 1}) {
    final group = three.Group();
    final isGoldTier = tier >= 5;

    final wallMat = three.MeshPhongMaterial({
      "color": isGoldTier ? 0xFFF8E1 : 0xFFFFFF,
      "shininess": 20,
      "flatShading": true,
    });
    final woodMat = three.MeshPhongMaterial({
      "color": 0x4E342E,
      "shininess": 20,
    });
    final roofMat = three.MeshPhongMaterial({
      "color": isGoldTier ? 0xFFA000 : (tier >= 3 ? 0x00897B : 0xBF360C),
      "emissive": isGoldTier ? 0x442200 : 0x000000,
      "shininess": 35,
      "flatShading": true,
    });
    final goldMat = three.MeshPhongMaterial({
      "color": 0xFFA000,
      "shininess": 90,
    });

    final foundation = three.Mesh(three.BoxGeometry(3.8, 0.3, 3.0), woodMat);
    foundation.position.y = 0.15;
    group.add(foundation);

    final walls = three.Mesh(three.BoxGeometry(3.4, 2.4, 2.6), wallMat);
    walls.position.y = 1.35;
    group.add(walls);

    final roof = three.Mesh(three.ConeGeometry(2.8, 1.6, 4), roofMat);
    roof.position.y = 3.35;
    roof.rotation.y = three.Math.pi / 4;
    group.add(roof);

    final finial = three.Mesh(three.SphereGeometry(0.2, 10, 10), goldMat);
    finial.position.y = 4.2;
    group.add(finial);

    final door = three.Mesh(three.BoxGeometry(0.7, 1.3, 0.08), woodMat);
    door.position.set(0, 0.8, 1.32);
    group.add(door);

    final windowMat = three.MeshBasicMaterial({"color": 0xFFE082});
    for (int side in [-1, 1]) {
      final window = three.Mesh(three.BoxGeometry(0.55, 0.55, 0.06), windowMat);
      window.position.set(side * 1.0, 1.5, 1.32);
      group.add(window);
    }

    final s = tier == 1
        ? 0.75
        : (tier == 2 ? 0.85 : (tier == 3 ? 0.95 : (tier == 4 ? 1.05 : 1.15)));
    group.scale.set(s, s, s);
    return group;
  }

  three.Object3D _buildProceduralMosque({int tier = 1}) {
    final group = three.Group();
    final isGoldTier = tier >= 5;

    final marbleMat = three.MeshPhongMaterial({
      "color": 0xFFFFFF,
      "emissive": 0x111111,
      "specular": 0xFFFFFF,
      "shininess": 80,
      "flatShading": true,
    });
    final goldMat = three.MeshPhongMaterial({
      "color": 0xFFA000,
      "emissive": 0x6A4400,
      "shininess": 100,
    });
    final domeColor = isGoldTier ? 0xFFA000 : (tier >= 3 ? 0x00897B : 0xFFA000);
    final domeMat = three.MeshPhongMaterial({
      "color": domeColor,
      "emissive": isGoldTier ? 0x553300 : 0x00332A,
      "shininess": 95,
    });
    final darkMarble = three.MeshPhongMaterial({
      "color": 0xE0E0E0,
      "shininess": 40,
      "flatShading": true,
    });

    final platform = three.Mesh(three.BoxGeometry(6.6, 0.5, 5.0), darkMarble);
    platform.position.y = 0.25;
    group.add(platform);

    final hall = three.Mesh(three.BoxGeometry(5.0, 2.2, 3.8), marbleMat);
    hall.position.y = 1.35;
    group.add(hall);

    for (int c = -2; c <= 2; c++) {
      final col = three.Mesh(
        three.CylinderGeometry(0.16, 0.2, 2.2, 10),
        marbleMat,
      );
      col.position.set(c * 1.0, 1.35, 1.95);
      group.add(col);
    }

    final dome = three.Mesh(three.SphereGeometry(1.6, 18, 16), domeMat);
    dome.position.y = 4.7;
    dome.scale.set(1.0, 0.85, 1.0);
    group.add(dome);

    final finial = three.Mesh(three.ConeGeometry(0.18, 0.9, 8), goldMat);
    finial.position.y = 5.9;
    group.add(finial);

    final crescent = three.Mesh(
      three.TorusGeometry(0.22, 0.05, 6, 12, three.Math.pi * 1.4),
      goldMat,
    );
    crescent.position.set(0, 6.45, 0);
    group.add(crescent);

    final minaretCount = tier == 1 ? 2 : 4;
    final minaretCoords = minaretCount == 2
        ? [
            [-1, 1],
            [1, 1],
          ]
        : [
            [-1, -1],
            [1, -1],
            [-1, 1],
            [1, 1],
          ];

    for (final mc in minaretCoords) {
      final mx = mc[0];
      final mz = mc[1];
      final mGroup = three.Group();
      mGroup.position.set(mx * 2.9, 0, mz * 2.2);

      final shaft = three.Mesh(
        three.CylinderGeometry(0.26, 0.36, 5.4, 12),
        marbleMat,
      );
      shaft.position.y = 3.0;
      mGroup.add(shaft);

      final balcony1 = three.Mesh(
        three.TorusGeometry(0.44, 0.06, 6, 14),
        goldMat,
      );
      balcony1.position.y = 4.8;
      balcony1.rotation.x = three.Math.pi / 2;
      mGroup.add(balcony1);

      final mDome = three.Mesh(three.SphereGeometry(0.36, 12, 10), domeMat);
      mDome.position.y = 5.7;
      mDome.scale.set(1.0, 1.3, 1.0);
      mGroup.add(mDome);

      final spire = three.Mesh(three.ConeGeometry(0.1, 0.8, 8), goldMat);
      spire.position.y = 6.4;
      mGroup.add(spire);

      group.add(mGroup);
    }

    final s = tier == 1
        ? 0.75
        : (tier == 2 ? 0.88 : (tier == 3 ? 1.0 : (tier == 4 ? 1.15 : 1.3)));
    group.scale.set(s, s, s);
    return group;
  }

  three.Object3D _buildProceduralPalace({int tier = 1}) {
    final group = three.Group();
    final isGoldTier = tier >= 5;

    final marbleMat = three.MeshPhongMaterial({
      "color": isGoldTier ? 0xFFF8E1 : 0xFFFFFF,
      "emissive": isGoldTier ? 0x443300 : 0x111111,
      "specular": 0xFFFFFF,
      "shininess": 85,
      "flatShading": true,
    });
    final goldMat = three.MeshPhongMaterial({
      "color": 0xFFA000,
      "emissive": 0x6A4400,
      "shininess": 100,
    });
    final darkMarble = three.MeshPhongMaterial({
      "color": 0xE0E0E0,
      "shininess": 40,
      "flatShading": true,
    });
    final emeraldMat = three.MeshPhongMaterial({
      "color": 0x00C853,
      "emissive": 0x004D1A,
      "shininess": 90,
    });

    final platform = three.Mesh(three.BoxGeometry(7.2, 0.6, 5.6), darkMarble);
    platform.position.y = 0.3;
    group.add(platform);

    final tier1 = three.Mesh(three.BoxGeometry(5.6, 2.4, 4.2), marbleMat);
    tier1.position.y = 1.5;
    group.add(tier1);

    final tier2 = three.Mesh(three.BoxGeometry(4.0, 1.8, 3.0), marbleMat);
    tier2.position.y = 3.6;
    group.add(tier2);

    final centerDome = three.Mesh(three.SphereGeometry(1.5, 18, 16), goldMat);
    centerDome.position.y = 5.3;
    centerDome.scale.set(1.0, 0.85, 1.0);
    group.add(centerDome);

    final spire = three.Mesh(three.ConeGeometry(0.18, 0.9, 8), goldMat);
    spire.position.y = 6.4;
    group.add(spire);

    final gem = three.Mesh(three.SphereGeometry(0.16, 8, 8), emeraldMat);
    gem.position.y = 7.0;
    group.add(gem);

    for (int sx in [-1, 1]) {
      final sideDome = three.Mesh(three.SphereGeometry(0.8, 14, 12), goldMat);
      sideDome.position.set(sx * 2.1, 3.2, 0);
      group.add(sideDome);
    }

    for (int mx in [-1, 1]) {
      for (int mz in [-1, 1]) {
        final tGroup = three.Group();
        tGroup.position.set(mx * 3.1, 0, mz * 2.4);

        final tower = three.Mesh(three.BoxGeometry(0.9, 4.8, 0.9), marbleMat);
        tower.position.y = 2.4;
        tGroup.add(tower);

        final tRoof = three.Mesh(three.ConeGeometry(0.65, 1.2, 4), goldMat);
        tRoof.position.y = 5.4;
        tRoof.rotation.y = three.Math.pi / 4;
        tGroup.add(tRoof);

        group.add(tGroup);
      }
    }

    final stair = three.Mesh(three.BoxGeometry(2.0, 0.4, 1.0), darkMarble);
    stair.position.set(0, 0.4, 2.3);
    group.add(stair);

    final portal = three.Mesh(three.BoxGeometry(1.4, 2.0, 0.1), goldMat);
    portal.position.set(0, 1.4, 2.12);
    group.add(portal);

    final s = tier == 1
        ? 0.75
        : (tier == 2 ? 0.88 : (tier == 3 ? 1.0 : (tier == 4 ? 1.15 : 1.3)));
    group.scale.set(s, s, s);
    return group;
  }

  three.Object3D _fallbackForType(RewardType type, {int tier = 1}) {
    switch (type) {
      case RewardType.palmTree:
        return _buildProceduralPalm(tier: tier);
      case RewardType.tree:
        return _buildProceduralTree(tier: tier);
      case RewardType.treasure:
        return _buildProceduralChest(tier: tier);
      case RewardType.house:
        return _buildProceduralHouse(tier: tier);
      case RewardType.palace:
        return _buildProceduralPalace(tier: tier);
      case RewardType.mosque:
        return _buildProceduralMosque(tier: tier);
    }
  }

  bool _isFarEnough(double x, double z) {
    if (!_isPlantable(x, z)) return false;

    for (final e in _savedEntries) {
      final dx = x - e.x;
      final dz = z - e.z;
      if ((dx * dx + dz * dz) < (_kMinSpacing * _kMinSpacing)) return false;
    }
    return true;
  }

  three.Vector3 _nextSpawnPosForType(RewardType type) {
    double x = 0;
    double z = 0;
    double y = 0;
    int tries = 0;

    switch (type) {
      case RewardType.palmTree:
        do {
          // النخيل في النصف الشرقي، والشجر في الغربي — التمييز القديم نفسه
          // لكن على مستطيل الجزيرة الجديد لا على ضفّتي النهر.
          x = 4.0 + _rng.nextDouble() * 78.0;
          z = _kPlantMinZ + _rng.nextDouble() * (_kPlantMaxZ - _kPlantMinZ);
          tries++;
        } while (!_isFarEnough(x, z) && tries < 90);
        break;

      case RewardType.tree:
        do {
          x = -76.0 + _rng.nextDouble() * 80.0;
          z = _kPlantMinZ + _rng.nextDouble() * (_kPlantMaxZ - _kPlantMinZ);
          tries++;
        } while (!_isFarEnough(x, z) && tries < 90);
        break;

      case RewardType.palace:
      case RewardType.mosque:
        do {
          // مستطيل داخل بيضاوي الهضبة (١٥ × ١٠٫٦): أركانه عند نصف قطر طبيعي
          // ٠٫٦٩، فتظل الظلال على السطح لا في الهواء.
          x = 17.0 + _rng.nextDouble() * 14.0;
          z = 17.0 + _rng.nextDouble() * 9.0;
          tries++;
        } while (!_isFarEnough(x, z) && tries < 90);
        break;

      case RewardType.house:
        do {
          x = -76.0 + _rng.nextDouble() * 58.0;
          z = 10.0 + _rng.nextDouble() * 66.0;
          tries++;
        } while (!_isFarEnough(x, z) && tries < 90);
        break;

      case RewardType.treasure:
        do {
          final isEast = _rng.nextBool();
          x = isEast
              ? 10.0 + _rng.nextDouble() * 72.0
              : -10.0 - _rng.nextDouble() * 66.0;
          z = _kPlantMinZ + _rng.nextDouble() * (_kPlantMaxZ - _kPlantMinZ);
          tries++;
        } while (!_isFarEnough(x, z) && tries < 90);
        break;
    }

    y = _calculateGroundElevation(x, z);
    return three.Vector3(x, y, z);
  }

  /// هل تصلح ([x], [z]) لغرسة؟ مرج الجزيرة، وبعيدة عن كل موديل قائم بمسافة
  /// [_kMinSpacing] على الأقل.
  bool _hasRoomAt(double x, double z) {
    if (!_isPlantable(x, z)) return false;
    for (final e in _savedEntries) {
      final dx = x - e.x;
      final dz = z - e.z;
      if (dx * dx + dz * dz < _kMinSpacing * _kMinSpacing) return false;
    }
    return true;
  }

  /// يحاول إيجاد موقع في حلقة حول ما تنظر إليه الكاميرا الآن. النخيل والكنز
  /// في نصفها الشرقي، والشجر والبيوت في نصفها الغربي — نفس تمييز المناطق
  /// القديم، لكن بالنسبة للكاميرا بدل مركز العالم.
  three.Vector3? _tryPlantRing(
    double inner,
    double outer,
    RewardType type,
    int tries, {
    bool biased = true,
  }) {
    final cx = _controls.target.x;
    final cz = _controls.target.z;
    final bool east =
        biased && (type == RewardType.palmTree || type == RewardType.treasure);
    final bool west =
        biased && (type == RewardType.tree || type == RewardType.house);

    for (var i = 0; i < tries; i++) {
      final r = inner + _rng.nextDouble() * (outer - inner);
      double a = _rng.nextDouble() * pi * 2;
      if (east) {
        a = (_rng.nextDouble() - 0.5) * pi;
      } else if (west) {
        a = (_rng.nextDouble() - 0.5) * pi + pi;
      }
      final x = cx + r * cos(a);
      final z = cz + r * sin(a);
      if (_hasRoomAt(x, z)) {
        return three.Vector3(x, _calculateGroundElevation(x, z), z);
      }
    }
    return null;
  }

  /// موقع الغرس اليدوي: حول الكاميرا أولًا، ثم دوائر أوسع إن كانت المنطقة
  /// مزدحمة، ثم مناطق العالم القديمة كملاذ أخير.
  three.Vector3 _nextPlantPosForType(RewardType type) {
    const rings = [
      [10.0, 22.0],
      [22.0, 34.0],
      [34.0, 48.0],
    ];
    // أولًا الجهة المفضّلة: النخيل شرقًا والشجر غربًا.
    for (final ring in rings) {
      final pos = _tryPlantRing(ring[0], ring[1], type, 30);
      if (pos != null) return pos;
    }
    // ثم الحلقة كاملة بلا تمييز جهة، حتى لا يقفز الهدف إلى طرف الأرض حين
    // تمتلئ الجهة المفضّلة.
    for (final ring in rings) {
      final pos = _tryPlantRing(ring[0], ring[1], type, 24, biased: false);
      if (pos != null) return pos;
    }
    return _nextSpawnPosForType(type);
  }

  /// هل تقع [p] داخل الكادر بهامش مريح؟ تُحسب إحداثيات NDC من مصفوفتَي العرض
  /// والإسقاط، فلا حاجة لاستنتاج fov أو aspect يدويًا.
  bool _isInSafeFrame(three.Vector3 p, {double margin = 0.8}) {
    _camera.updateMatrixWorld(true);
    final view = p.clone().applyMatrix4(_camera.matrixWorldInverse);
    if (view.z > -0.5) return false; // خلف الكاميرا
    final ndc = view.applyMatrix4(_camera.projectionMatrix);
    return ndc.x.abs() <= margin && ndc.y.abs() <= margin;
  }

  /// يُنعّم الكاميرا نحو الغرسة الجديدة عند الحاجة فقط.
  void _revealPlant(three.Vector3 p) {
    if (_isInSafeFrame(p)) return; // ظاهرة أصلًا — لا نُحرّك شيئًا
    _flyCameraFrom = _camera.position.clone();
    _flyOriginTarget = _controls.target.clone();
    _flyTarget = three.Vector3(p.x, p.y + 1.6, p.z);
    _flyStartMs = DateTime.now().millisecondsSinceEpoch;
  }

  /// وميض ذهبي قصير عند ارتقاء نوع إلى مرحلة أعلى: جزيئات صغيرة تتصاعد
  /// وتخفت معًا. الجزيئات تُزال من المشهد بعد ١٫٤ ثانية، فلا تتراكم.
  void _spawnGoldBurst(three.Vector3 at) {
    final group = three.Group();
    group.position.set(at.x, at.y + 0.25, at.z);

    // مادة واحدة لكل الوميض: الخفوت جماعي، وهو المطلوب بصريًا، وأرخص بكثير
    // من مادة لكل جزيء.
    final material = three.MeshBasicMaterial({
      "color": 0xFFD54F,
      "transparent": true,
      "opacity": 0.95,
      "blending": three.AdditiveBlending,
      "depthWrite": false,
    });
    final geometry = three.SphereGeometry(1, 6, 6);

    final velocities = <three.Vector3>[];
    for (var i = 0; i < 20; i++) {
      final size = 0.06 + _rng.nextDouble() * 0.07;
      final particle = three.Mesh(geometry, material);
      particle.scale.set(size, size, size);
      group.add(particle);
      velocities.add(
        three.Vector3(
          (_rng.nextDouble() - 0.5) * 0.18,
          0.16 + _rng.nextDouble() * 0.22,
          (_rng.nextDouble() - 0.5) * 0.18,
        ),
      );
    }

    _scene.add(group);
    _goldBursts.add(
      _GoldBurst(
        group,
        velocities,
        material,
        DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  Future<three.Object3D?> _loadGLB(
    String path,
    RewardType type, {
    int tier = 1,
  }) async {
    // The same file can serve two tiers (e.g. the palm reuses the tier-4 model
    // for tier 5), and the cached copy is already scaled for its tier, so the
    // tier has to be part of the key.
    final cacheKey = '$path#$tier';
    if (_glbCache.containsKey(cacheKey)) {
      return _glbCache[cacheKey]!.clone(true);
    }

    try {
      debugPrint('📥 Loading GLB: $path (tier $tier)');
      final loader = three_jsm.GLTFLoader();
      final gltf = await loader
          .loadAsync(_prototypeModelAssetPath(path))
          .timeout(const Duration(seconds: 15));

      if (gltf == null || gltf["scene"] == null) {
        debugPrint('⚠️ GLB scene is null for $path');
        return null;
      }

      final scene = gltf["scene"];

      scene.traverse((child) {
        if (child is three.Mesh) {
          final materials = child.material is List
              ? child.material as List
              : [child.material];
          for (final mat in materials) {
            if (mat != null) {
              mat.side = three.DoubleSide;

              // The exports ship metallicFactor 1.0, and this scene has no
              // environment map. A fully metallic surface reflects only its
              // environment, so it renders pure black — which is exactly how
              // every tree arrived on screen the first time the models loaded.
              // Leaves and bark are dielectric anyway.
              mat.metalness = 0.0;

              if (mat.map != null) {
                // glTF declares alphaMode MASK for every staged model. The old
                // code forced alpha blending on top of the cutout, which makes
                // leaf cards fight over draw order; a plain cutout is what the
                // file asks for, and it is cheaper.
                mat.transparent = false;
                mat.alphaTest = 0.5;
              }

              if (tier == 5) {
                // Gold without an environment map has to come from the base
                // colour and a little self-illumination, not from metalness —
                // metalness here would swing straight back to black.
                mat.color.setHex(0xFFD700);
                mat.roughness = 0.35;
                mat.emissive.setHex(0x2A1E00);
              }

              mat.needsUpdate = true;
            }
          }
        }
      });

      // The loader's image object cannot be uploaded as it is, so the texture
      // pixels are handed over as raw bytes. Without this every model renders
      // as a black silhouette.
      makeTexturesUploadable(scene);

      // three_dart cannot clone 32-bit index buffers, and every instance after
      // the first is a clone — so this has to run before the model is cached.
      makeModelCloneable(scene);
      fitModelToGround(scene, tierHeight(tier));
      _glbCache[cacheKey] = scene;
      debugPrint('✅ GLB cached: $cacheKey');
      return scene.clone(true);
    } catch (e) {
      debugPrint('⚠️ GLB failed for $path: $e');
      return null;
    }
  }

  /// Replaces the model child of [model] with the staged GLB, when the type
  /// and tier have one. Runs through [_glbQueue] so only one model parses at a
  /// time.
  Future<void> _upgradeToGLB(_AnimatedModel model) async {
    final tier = model.tier;
    final revision = model.revision;
    final path = resolveTierModelPath(model.type, tier);
    if (path == null) return;
    // قد يكون النوع ارتقى بينما كان هذا الطلب في الطابور: تحميل المرحلة
    // القديمة أولًا يُظهر الموديل صغيرًا ثم يكبّره بعد ثوانٍ، وهو وميض
    // حجم لا معنى له. الطلب الأحدث وحده هو الذي يُنفَّذ.
    if (model.tier != tier) return;

    try {
      final glb = await _loadGLB(path, model.type, tier: tier);
      if (glb == null || _disposed) return;
      // The entry may have been undone, or the screen rebuilt, while the model
      // was parsing.
      if (model.mesh.parent == null) return;
      if (model.revision != revision || model.tier != tier) return;

      // نضبط المقاس واللون قبل الاستبدال، فلا تظهر نسخة بمقاس خاطئ لإطار.
      _styleModelChild(model, glb);
      final oldChild = model.modelChild;
      if (oldChild != null) model.mesh.remove(oldChild);
      model.mesh.add(glb);
      model.modelChild = glb;
      model.glbActive = true;
      model.glbTier = tier;
      debugPrint('⬆️ Model active: ${model.type} (Tier $tier)');
    } catch (e) {
      debugPrint('⚠️ Upgrade failed for ${model.type} (Tier $tier): $e');
    }
  }

  void _enqueueUpgrade(_AnimatedModel model) {
    _glbQueue = _glbQueue
        .then((_) async {
          if (_disposed) return;
          await _upgradeToGLB(model);
        })
        .catchError((Object e) {
          debugPrint('⚠️ GLB queue: $e');
        });
  }

  /// يطبّق ارتفاع المرحلة ولونها على نسخة GLB جديدة (موادها مستقلة).
  void _styleModelChild(_AnimatedModel model, three.Object3D child) {
    if (hasTierModels(model.type)) {
      final height = modelInstanceHeight(
        model.tier,
        model.stage,
        model.scaleMultiplier,
      );
      fitModelToGround(
        child,
        height,
        sink: _groundSinkOf(model.type, model.tier, height),
      );
    }
    _applyTint(child, model.tint);
    model.appliedTint = model.tint;

    // التمايل يُثبَّت على نسخة الـGLB وحدها: هي التي تحمل شبكة السعف. البديل
    // الإجرائي لا يحتاجه، وموديلات المباني والكنوز خارج النطاق عن قصد.
    if (model.type == RewardType.palmTree || model.type == RewardType.tree) {
      installModelSway(
        child,
        amplitudeFraction: model.type == RewardType.palmTree
            ? kPalmSwayFraction
            : kTreeSwayFraction,
        clock: _swayClock,
      );
    }
  }

  /// كم يُدفن الموديل تحت الأرض: قاعدة النخلة العشبية كبيرة في المرتبة الأولى،
  /// والشجر جذعه في الأسفل. التفاصيل في `modelGroundSink`.
  double _groundSinkOf(RewardType type, int tier, double height) =>
      modelGroundSink(
        isPalm: type == RewardType.palmTree,
        tier: tier,
        height: height,
      );

  /// يمزج مواد الموديل نحو لون المرحلة. المواد هنا ملك الموديل وحده
  /// (الإجرائية تُبنى جديدة، و`Mesh.clone` يستنسخ مواد الـGLB)، فلا تتلوّن
  /// بقية الحديقة معها. نستبعد المادة المكرّرة لأن الموديل الإجرائي يشارك
  /// بعض المواد بين عدة أجزاء، ولو مزجناها لكل جزء لتضاعف اللون.
  void _applyTint(three.Object3D root, int? tint) {
    if (tint == null) return;
    final target = three.Color(tint);
    final done = <three.Material>{};
    root.traverse((node) {
      if (node is! three.Mesh) return;
      final raw = node.material;
      if (raw is List) {
        for (final mat in raw) {
          if (mat is three.Material && done.add(mat)) {
            _tintMaterial(mat, target);
          }
        }
      } else if (raw is three.Material && done.add(raw)) {
        _tintMaterial(raw, target);
      }
    });
  }

  void _tintMaterial(three.Material mat, three.Color tint) {
    // اللون هنا يُضرب في صورة الخامة، فالمادة البيضاء تُظهر الصورة كما هي.
    // 0.8 كان مناسبًا للموديلات الإجرائية المسطّحة، لكنه على نخيل الـGLB يمحو
    // الخامة: سعف المرتبة ٢ يخرج نعناعيًا والثالثة ليمونيًا. 0.45 يعطي صبغة
    // واضحة مع بقاء تفاصيل السعف والجذع، والوهج يتولّى بقية الإحساس بالترقية.
    mat.color.lerp(tint, 0.45);
    final emissive = mat.emissive;
    if (emissive != null) emissive.lerp(tint, 0.18);
    mat.needsUpdate = true;
  }

  /// يبني الطفل الإجرائي بمقاسات المرحلة والتكبير واللون.
  three.Object3D _buildModelChild(_AnimatedModel model) {
    final child = _fallbackForType(model.type, tier: model.tier);
    if (hasTierModels(model.type)) {
      final height = modelInstanceHeight(
        model.tier,
        model.stage,
        model.scaleMultiplier,
      );
      fitModelToGround(
        child,
        height,
        sink: _groundSinkOf(model.type, model.tier, height),
      );
    } else {
      child.scale.multiplyScalar(model.scaleMultiplier);
    }
    _applyTint(child, model.tint);
    return child;
  }

  /// مقياس الزينة الأرضية (الظل والكومة) بالنسبة لارتفاع النموذج.
  double _stageScaleOf(
    RewardType type,
    int tier,
    double multiplier, [
    int stage = 0,
  ]) {
    return hasTierModels(type)
        ? (modelInstanceHeight(tier, stage, multiplier) / 3.0).clamp(0.35, 3.0)
        : (1.0 + (tier - 1) * 0.08) * multiplier;
  }

  void _refreshGroundDressing(_AnimatedModel model) {
    final stageScale = _stageScaleOf(
      model.type,
      model.tier,
      model.scaleMultiplier,
      model.stage,
    );
    model.shadowChild?.scale.set(stageScale, stageScale, 1);
    model.moundChild?.scale.set(stageScale, 0.18, stageScale);
    final ring = model.decorRing;
    if (ring != null) {
      final r = 1.0 + stageScale * 0.55;
      ring.scale.set(r, r, 1);
    }
  }

  /// يحدّث موديلًا قائمًا بعد تغيّر مرحلته، دون حذف الغرسة وإعادة زرعها.
  void _restyleModel(_AnimatedModel model) {
    model.revision++;
    _refreshGroundDressing(model);

    final existing = model.modelChild;
    // إزالة التلوين لا يمكن أن تتم على نفس المادة (اللون تراكمي)، فنعيد بناء
    // الطفل ونطلب الـGLB من جديد بدل الاكتفاء بإعادة القياس.
    final clearingTint = model.tint == null && model.appliedTint != null;
    if (!clearingTint &&
        model.glbActive &&
        existing != null &&
        model.glbTier == model.tier) {
      // نفس ملف الـGLB: يكفي إعادة ضبط الارتفاع (وقد يتغيّر التكبير وحده).
      // نفصله لحظة القياس لأن `Box3` يقيس في إحداثيات العالم، والمجموعة
      // الأم موضوعة على الأرض في مكانها.
      final parent = existing.parent;
      parent?.remove(existing);
      final height = modelInstanceHeight(
        model.tier,
        model.stage,
        model.scaleMultiplier,
      );
      fitModelToGround(
        existing,
        height,
        sink: _groundSinkOf(model.type, model.tier, height),
      );
      parent?.add(existing);
      // قد يتغيّر اللون داخل التير نفسه (المرحلة ١ ← ٢)، فنطبّقه مرة واحدة.
      if (model.appliedTint != model.tint) {
        _applyTint(existing, model.tint);
        model.appliedTint = model.tint;
      }
      return;
    }

    final child = _buildModelChild(model);
    if (existing != null) model.mesh.remove(existing);
    model.mesh.add(child);
    model.modelChild = child;
    model.glbActive = false;
    model.glbTier = 0;
    if (hasTierModels(model.type)) _enqueueUpgrade(model);
  }

  three.Vector3? addModelAt({
    RewardType type = RewardType.palmTree,
    int tier = 1,
    int stage = 0,
    double scaleMultiplier = 1.0,
    int? tint,
    double? x,
    double? z,
    double? y,
    bool persist = true,
    bool ignoreCap = false,
    bool reveal = false,
    bool isDecor = false,
    int? expiresAt,
    bool track = true,
    _SavedEntry? savedEntry,
  }) {
    if (_animatedModels.length >= _kMaxSceneModels && !ignoreCap) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            '🌟 بلغت جنتك أوج نضارتها وازدهارها!',
            textDirection: TextDirection.rtl,
            style: TextStyle(fontSize: 16),
          ),
          backgroundColor: Color(0xFF1B5E20),
          duration: Duration(seconds: 2),
        ),
      );
      return null;
    }

    final calculatedPos = (x == null || z == null)
        ? (reveal ? _nextPlantPosForType(type) : _nextSpawnPosForType(type))
        : three.Vector3(x, y ?? _calculateGroundElevation(x, z), z);

    final group = three.Group();
    group.position.set(calculatedPos.x, calculatedPos.y, calculatedPos.z);
    group.rotation.y = three.Math.randFloat(0, three.Math.pi * 2);

    final model = _AnimatedModel(
      group,
      DateTime.now().millisecondsSinceEpoch,
      type,
      tier: tier,
      stage: stage,
      scaleMultiplier: scaleMultiplier,
      tint: tint,
      isDecor: isDecor,
      expiresAt: expiresAt,
    );

    // البديل الإجرائي يظهر فورًا، ثم يُستبدل بالـGLB عند وصوله. كلاهما
    // مضبوط على نفس الارتفاع، فلا يحدث انكماش مفاجئ.
    final procedural = _buildModelChild(model);
    group.add(procedural);
    model.modelChild = procedural;
    model.appliedTint = tint;

    // مقاسات الظل والكومة تتبع المرحلة بدل ثباتها: كومة بعرض ١٫٣ تحت شجرة
    // ارتفاعها ١٫٢ تجعل الشتلة تبدو غارقة في جبل تراب.
    final stageScale = _stageScaleOf(type, tier, scaleMultiplier, stage);

    // 1. Soft Dark Contact Shadow Decal on the ground
    final shadowRadius =
        (type == RewardType.palace || type == RewardType.mosque)
        ? 4.5
        : (type == RewardType.house
              ? 2.5
              : (type == RewardType.treasure ? 1.4 : 1.8));
    final shadowMat = three.MeshBasicMaterial({
      "color": 0x061F12,
      "transparent": true,
      "opacity": 0.42,
      "side": three.DoubleSide,
    });
    final shadowDecal = three.Mesh(
      three.CircleGeometry(radius: shadowRadius, segments: 14),
      shadowMat,
    );
    shadowDecal.rotation.x = -three.Math.pi / 2;
    shadowDecal.position.y = 0.02;
    shadowDecal.scale.set(stageScale, stageScale, 1);
    group.add(shadowDecal);
    model.shadowChild = shadowDecal;

    // 2. Earthen Root Mound for Trees and Palms
    if (type == RewardType.tree || type == RewardType.palmTree) {
      // مادة واحدة مشتركة: كل موديل كان يخصّص مادة خاصة بالكومة، أي ١٢٠ مادة
      // متطابقة في مشهد مملوء. المشاركة تجعل تحديث الخامة مرة واحدة يكفي.
      _moundMat ??= three.MeshPhongMaterial({
        "color": 0x7C8A64,
        "emissive": 0x0B1208,
        "shininess": 6,
        "flatShading": false,
      });
      final soilMound = three.Mesh(three.DodecahedronGeometry(0.65), _moundMat);
      soilMound.scale.set(stageScale, 0.18, stageScale);
      soilMound.position.y = 0.04;
      group.add(soilMound);
      model.moundChild = soilMound;
    }

    // 3. حلقة ذهبية خفيفة: علامة الزينة المؤقتة الوحيدة (لا نغيّر لون
    //    الموديل نفسه حتى لا يختلط بالنماذج الدائمة).
    if (isDecor) {
      final ring = three.Mesh(
        three.TorusGeometry(1, 0.055, 6, 40),
        three.MeshBasicMaterial({
          "color": 0xFFD54F,
          "transparent": true,
          "opacity": 0.5,
          "blending": three.AdditiveBlending,
          "depthWrite": false,
        }),
      );
      ring.rotation.x = -three.Math.pi / 2;
      ring.position.y = 0.05;
      final r = 1.0 + stageScale * 0.55;
      ring.scale.set(r, r, 1);
      group.add(ring);
      model.decorRing = ring;
    }

    _scene.add(group);
    _animatedModels.add(model);

    // السجل يُنشأ دائمًا (حتى للنماذج المحمّلة) كي تراه دوال التباعد
    // و`_writeSaved`؛ `persist` يتحكم بالكتابة فقط. النماذج العرضية (`track:
    // false`) لا سجل لها أصلًا، فلا تتسرّب إلى الحفظ عند أول كتابة لاحقة.
    if (track) {
      final entry =
          savedEntry ??
          _SavedEntry(
            type,
            calculatedPos.x,
            calculatedPos.y,
            calculatedPos.z,
            tier: tier,
            stage: stage,
            isDecor: isDecor,
            expiresAt: expiresAt,
          );
      if (!_savedEntries.contains(entry)) _savedEntries.add(entry);
      model.entry = entry;
    }

    // The procedural mesh above is what appears immediately; the staged GLB is
    // swapped in asynchronously once it parses, so a slow device never waits on
    // the model before the garden grows.
    if (hasTierModels(type)) _enqueueUpgrade(model);

    if (isDecor && track) _sessionDecor.add(model);
    if (persist) _writeSaved();

    // الغرسة اليدوية وحدها تُحرّك الكاميرا: المزامنة والاسترجاع لا يقفزان
    // بالمستخدم إلى مكان آخر.
    if (reveal) _revealPlant(calculatedPos);
    return calculatedPos;
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          textDirection: TextDirection.rtl,
          style: const TextStyle(fontSize: 13),
        ),
        backgroundColor: const Color(0xFF1B5E20),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  /// الضغطة العادية: آخر زينة أُضيفت في هذه الجلسة (وليست مكافأة دائمة).
  void _undoLastDecor() {
    while (_sessionDecor.isNotEmpty) {
      final model = _sessionDecor.last;
      if (!_animatedModels.contains(model)) {
        _sessionDecor.removeLast();
        continue;
      }
      _removeModel(model);
      _writeSaved();
      setState(() {});
      return;
    }
    _toast('لا توجد زينة جديدة في هذه الجلسة');
  }

  /// الضغط المطوّل: حذف آخر مكافأة نهائيًا من السجل وخصمها من عدّاد الذكر.
  Future<void> _confirmPermanentUndo() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: const Color(0xFF0D2818),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: const BorderSide(color: Color(0x55FFD700)),
          ),
          title: const Text(
            'تراجع دائم',
            style: TextStyle(fontSize: 20, color: Color(0xFFFFD700)),
          ),
          content: const Text(
            'سيُحذف آخر ذكر من سجل المكافآت، وتُخصم واحدة من عدّاد الذكر '
            'المرتبط به. لا يمكن التراجع عن هذه الخطوة.',
            style: TextStyle(fontSize: 13, height: 1.6, color: Colors.white70),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text(
                'إلغاء',
                style: TextStyle(color: Colors.white70),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text(
                'احذف',
                style: TextStyle(
                  color: Colors.redAccent,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;

    final removed = await _storage.removeLastReward();
    if (removed == null) {
      _toast('لا توجد مكافآت للتراجع عنها');
      return;
    }
    final count = _storage.getDhikrCount(removed.dhikrId);
    if (count > 0) {
      await _storage.saveDhikrCount(removed.dhikrId, count - 1);
    }
    _applyEvolution();
    _toast('حُذفت آخر مكافأة (${removed.type.displayName}) نهائيًا');
  }

  void _startCinematicTour() {
    if (_tourWaypoints.isEmpty) return;
    _flyTarget = null;
    _flyOriginTarget = null;
    _flyCameraFrom = null;
    setState(() {
      _isCinematicTour = true;
      _autoRotate = false;
      _currentWaypointIndex = 0;
      _tourSegmentStartMs = DateTime.now().millisecondsSinceEpoch;
    });
    _tourLabelNotifier.value = _tourWaypoints[0].label;
    HapticFeedback.mediumImpact();
  }

  void _stopCinematicTour() {
    if (!_isCinematicTour) return;
    setState(() {
      _isCinematicTour = false;
    });
    _controls.update();
    HapticFeedback.lightImpact();
  }

  void _toggleCinematicTour() {
    if (_isCinematicTour) {
      _stopCinematicTour();
    } else {
      _startCinematicTour();
    }
  }

  /// Fit the complete 184-unit island width into the available horizontal
  /// field of view. Portrait screens need more distance; keep the camera
  /// inside the enlarged sky dome and preserve the original viewing direction.
  double get _prototypeHomeDistance {
    final aspect = (_width / _height).clamp(0.35, 2.4).toDouble();
    final verticalFov = aspect < 1.0 ? 56.0 : 44.0;
    final halfHorizontalFov =
        atan(tan(verticalFov * pi / 360.0) * aspect);
    final fitDistance = 184.0 / (2.0 * tan(halfHorizontalFov)) * 1.08;
    return fitDistance.clamp(221.0, 520.0).toDouble();
  }

  void _setPrototypeHomeCamera() {
    // Pivot at the visual centre of the island, not the terrain's arbitrary
    // y=1 origin. The camera offset is applied relative to that same pivot.
    const pivotX = 0.0;
    const pivotY = 4.0;
    const pivotZ = 0.0;
    final scale = _prototypeHomeDistance / 221.0;
    _controls.target.set(pivotX, pivotY, pivotZ);
    _camera.position.set(
      pivotX + 132 * scale,
      pivotY + 112 * scale,
      pivotZ + 138 * scale,
    );
    _camera.lookAt(_controls.target);
  }

  void _resetCamera() {
    _stopCinematicTour();
    if (widget.prototypeMode) {
      _setPrototypeHomeCamera();
    } else {
      _camera.position.set(_kHomeX, _kHomeY, _kHomeZ);
      _controls.target.set(_kHomeTargetX, _kHomeTargetY, _kHomeTargetZ);
    }
    _camera.lookAt(_controls.target);
    _controls.update();
  }

  /// يُربط بمصدر أحداث المشهد ([DomLikeListenable]) — نفس المصدر الذي يحرّك
  /// الكاميرا. يُستدعى مرة واحدة فقط؛ التكرار محمي بالعلم.
  void _bindScenePointer() {
    if (_scenePointerBound) return;
    final state = _globalKey.currentState;
    if (state == null) return;
    _scenePointerBound = true;
    debugPrint('👆 scene pointer bound');

    state.addEventListener('pointerdown', (dynamic e) {
      if (_isCinematicTour) {
        _stopCinematicTour();
      }
      final id = (e.pointerId as num).toInt();
      final down = Offset(
        (e.clientX as num).toDouble(),
        (e.clientY as num).toDouble(),
      );
      // إصبع ثالث، أو مؤشر سابق لم يصل حدث رفعه: ابدأ إيماءة نظيفة بدل أن
      // تبقى الحالة عالقة على إصبعين لا وجود لهما.
      if (_scenePointers.length >= 2 && !_scenePointers.containsKey(id)) {
        _scenePointers.clear();
        _endTwoFinger();
      }
      _scenePointers[id] = down;
      _sceneTapDown = down;
      _sceneTapDownMs = DateTime.now().millisecondsSinceEpoch;
      if (_terrainEditMode && _scenePointers.length == 1 && !_terrainEditorBusy) {
        final point = _terrainPointAt(down);
        if (point != null) {
          _terrainPointerActive = true;
          _terrainStrokePoints..clear()..add(point);
          _terrainFlattenTarget = _mainIslandTerrainWorld.edits.heightAt(point[0], point[1]);
          _terrainControlsWereEnabled = _controls.enabled;
          _controls.enabled = false;
        }
      }
      if (_scenePointers.length == 2) {
        if (_terrainPointerActive) { _terrainPointerActive = false; _terrainStrokePoints.clear(); _controls.enabled = _terrainControlsWereEnabled; }
        _beginTwoFinger();
      }
    });

    state.addEventListener('pointermove', (dynamic e) {
      final id = (e.pointerId as num).toInt();
      if (!_scenePointers.containsKey(id)) return;
      final position = Offset((e.clientX as num).toDouble(), (e.clientY as num).toDouble());
      _scenePointers[id] = position;
      if (_terrainPointerActive) _appendTerrainStrokePoint(position);
      _moveTwoFinger();
    });

    state.addEventListener('pointerup', (dynamic e) {
      final id = (e.pointerId as num).toInt();
      if (_terrainPointerActive) {
        _appendTerrainStrokePoint(Offset((e.clientX as num).toDouble(), (e.clientY as num).toDouble()));
        _finishTerrainStroke();
        _controls.enabled = _terrainControlsWereEnabled;
        _scenePointers.remove(id); _sceneTapDown = null;
        if (_scenePointers.length < 2) _endTwoFinger();
        return;
      }
      final wasTwoFinger = _twoFingerTouched;
      _scenePointers.remove(id);
      if (_scenePointers.length < 2) _endTwoFinger();
      if (_scenePointers.isEmpty) _twoFingerTouched = false;

      final down = _sceneTapDown;
      _sceneTapDown = null;
      if (down == null) return;
      final up = Offset(
        (e.clientX as num).toDouble(),
        (e.clientY as num).toDouble(),
      );
      // الإيماءة بإصبعين ليست لمسة فحص، حتى لو رُفعت الأصابع بسرعة.
      if (wasTwoFinger) return;
      final elapsed = DateTime.now().millisecondsSinceEpoch - _sceneTapDownMs;
      // السحبة تدير الكاميرا، فلا تُفتح بها بطاقة.
      if (elapsed > 450 || (up - down).distance > 14) return;
      _handleSceneTap(up);
    });
  }

  Offset? _twoFingerMidpoint() {
    if (_scenePointers.length < 2) return null;
    final points = _scenePointers.values.take(2).toList(growable: false);
    return (points[0] + points[1]) / 2;
  }

  double? _twoFingerDistance() {
    if (_scenePointers.length < 2) return null;
    final points = _scenePointers.values.take(2).toList(growable: false);
    return (points[0] - points[1]).distance;
  }

  void _beginTwoFinger() {
    _twoFingerTouched = true;
    _twoFingerMid = _twoFingerMidpoint();
    _twoFingerPrevDist = _twoFingerDistance();
  }

  void _endTwoFinger() {
    _twoFingerMid = null;
    _twoFingerPrevDist = null;
  }

  /// تحكم قياسي انسيابي كألعاب الهاتف الطبيعية:
  /// - إصبع واحد: سحب وتحرك مباشر في جميع الاتجاهات (Pan).
  /// - إصبعان يمين/شمال: دوران سلس للكاميرا بزاوية ٣٦٠ درجة حول الجزيرة.
  /// - إصبعان فوق/تحت أو قرص (Pinch): تقريب وإبعاد الكاميرا بسلاسة بدون قفل محور.
  void _moveTwoFinger() {
    final mid = _twoFingerMidpoint();
    final dist = _twoFingerDistance();
    if (mid == null) return;

    final lastMid = _twoFingerMid;
    final lastDist = _twoFingerPrevDist;
    _twoFingerMid = mid;
    _twoFingerPrevDist = dist;

    final viewportHeight = _controls.domElement.clientHeight;
    final vh = viewportHeight > 0 ? viewportHeight : 800;

    if (lastMid != null) {
      final delta = mid - lastMid;

      // 1. الدوران الأفقي بحركة الإصبعين يميناً ويساراً (Orbit Rotation 360°)
      if (delta.dx.abs() > 0.8) {
        _controls.rotateLeft(2 * pi * delta.dx / vh * _controls.rotateSpeed * 1.35);
      }

      // 2. التقريب والإبعاد حصرياً بضم وفتح الصباعين (Pinch Zoom):
      // ألغينا السحب الرأسي للأصابع لمنع أي تداخل مع الدوران
      if (dist != null && lastDist != null && lastDist > 0) {
        final distDelta = (dist - lastDist).abs();
        if (distDelta > 1.2) {
          final ratio = dist / lastDist;
          // فتح الصباعين (ratio > 1) = تقريب الكاميرا (Zoom In) -> scaleFactor < 1
          // ضم الصباعين (ratio < 1) = إبعاد الكاميرا (Zoom Out) -> scaleFactor > 1
          final scaleFactor = 1.0 / ratio;
          _controls.dollyIn(scaleFactor);
        }
      }

      _controls.update();
    }
  }

  /// لمسة على المشهد: شعاع من الكاميرا عبر نقطة اللمس، وأول موديل يصيبه
  /// يفتح بطاقته. نتسلّق من الجسم المصاب إلى جذر الغرسة، فتصلح الظلال
  /// وأكوام التراب كأهداف لمس أيضًا.
  ///
  /// البطاقة تُرسم داخل المشهد لا كـ bottom sheet: الفتح من حدث المؤشر
  /// كان يُغلق الشيت في نفس النقرة (نقرة المتصفح التالية تصيب الحاجز)،
  /// وبطاقة داخلية أيضًا أقرب لروح «فحص الموديل».
  void _handleSceneTap(Offset local) {
    if (_terrainEditMode || _animatedModels.isEmpty || _width <= 0 || _height <= 0) return;

    final ray = three.Raycaster();
    ray.setFromCamera(
      three.Vector2((local.dx / _width) * 2 - 1, -(local.dy / _height) * 2 + 1),
      _camera,
    );

    // نجمع الـMeshes نفسها ونمرّرها بلا تكرار: `intersectObjects(roots, true)`
    // يمرّ على كل Group في ثلاثي الأبعاد، و`Object3D.raycast` يطبع
    // «Object3D raycast todo» لكل واحد منها — مئات الأسطر في كل لمسة.
    final targets = <three.Object3D>[];
    final owner = <three.Object3D, _AnimatedModel>{};
    for (final m in _animatedModels) {
      m.mesh.traverse((child) {
        if (child is three.Mesh) {
          targets.add(child);
          owner[child] = m;
        }
      });
    }

    for (final hit in ray.intersectObjects(targets, false)) {
      final m = owner[hit.object];
      if (m != null) {
        debugPrint('🎯 Model tapped: ${m.type.name} (Tier ${m.tier})');
        setState(() {
          _inspectedType = m.type;
          _inspectedTier = m.tier;
          _inspectedStage = m.stage;
          _inspectedIsDecor = m.isDecor;
          _inspectedExpiresAt = m.expiresAt;
        });
        return;
      }
    }

    // لمسة على أرض فارغة تطوي البطاقة.
    if (_inspectedType != null) setState(() => _inspectedType = null);
  }

  /// بطاقة زجاجية صغيرة تصف الغرسة الملموسة: النوع، مرتبة النماء، وعدد
  /// المكافآت وراءها.
  Widget _buildInspectCard({
    required RewardType type,
    required int tier,
    required int stage,
    required bool isDecor,
    int? expiresAt,
  }) {
    final earned = _earnedByType[type] ?? 0;
    final permanent = _animatedModels
        .where((m) => m.type == type && !m.isDecor)
        .length;
    final decor = _animatedModels
        .where((m) => m.type == type && m.isDecor)
        .length;

    final stageLabel = switch (stage) {
      1 => 'تكبير',
      2 => 'تكبير وَلون',
      _ => 'الفسلة الأساسية',
    };
    final hoursLeft = expiresAt == null
        ? 0
        : ((expiresAt - DateTime.now().millisecondsSinceEpoch) / 3600000)
              .ceil()
              .clamp(0, 24);

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOut,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, (1 - t) * -10),
          child: child,
        ),
      ),
      child: GestureDetector(
        // يبتلع اللمسة كي لا تصل إلى الكانفس تحته.
        behavior: HitTestBehavior.opaque,
        onTap: () {},
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 8, 12),
              decoration: BoxDecoration(
                color: const Color(0xFF0D2818).withValues(alpha: 0.62),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: const Color(0xFFFFD700).withValues(alpha: 0.35),
                ),
              ),
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Image.asset(
                          GardenAssets.getIconAsset(type),
                          width: 30,
                          height: 30,
                          fit: BoxFit.contain,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                type.displayName,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFFFFD700),
                                ),
                              ),
                              Text(
                                isDecor
                                    ? 'زينة مؤقتة · المرتبة '
                                          '${NumberFormatter.toArabic(tier)}'
                                    : 'مرتبة النمو · المستوى '
                                          '${NumberFormatter.toArabic(tier)}'
                                          ' · $stageLabel',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.white70,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () =>
                              setState(() => _inspectedType = null),
                          icon: const Icon(
                            Icons.close,
                            size: 18,
                            color: Colors.white54,
                          ),
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    if (isDecor)
                      _buildInspectStat(
                        'متبقٍ من الزينة',
                        hoursLeft == 0
                            ? 'انتهت'
                            : '${NumberFormatter.toArabic(hoursLeft)} ساعة',
                      )
                    else
                      Row(
                        children: [
                          _buildInspectStat(
                            'إجمالي المكافآت',
                            NumberFormatter.toArabic(earned),
                          ),
                          const SizedBox(width: 16),
                          _buildInspectStat(
                            'في هذا المشهد',
                            NumberFormatter.toArabic(permanent),
                          ),
                          const SizedBox(width: 16),
                          _buildInspectStat(
                            'زينة',
                            NumberFormatter.toArabic(decor),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInspectStat(String label, String value) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(fontSize: 10, color: Colors.white54),
        ),
      ],
    );
  }

  /// بطاقة المكافأة. تُفتح من شريط الفلاتر بعد اختيار النوع ثانيًا.
  void _showRewardInfoModal(RewardType type, {int? tier, int? count}) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final total = count ?? (_earnedByType[type] ?? 0);
        final level = tier ?? modelTierForCount(total);
        final stage = modelStageForCount(total);
        final stageLabel = switch (stage) {
          1 => 'تكبير',
          2 => 'تكبير وَلون',
          _ => 'الفسلة الأساسية',
        };
        final decorCount = _animatedModels
            .where((m) => m.type == type && m.isDecor)
            .length;
        return Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFF0D2818).withValues(alpha: 0.95),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(
              color: const Color(0xFFFFD700).withValues(alpha: 0.3),
              width: 1,
            ),
          ),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Image.asset(
                      GardenAssets.getIconAsset(type),
                      width: 36,
                      height: 36,
                      fit: BoxFit.contain,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${type.displayName} في رياض الجنة',
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFFFD700),
                            ),
                          ),
                          Text(
                            'مرتبة النمو: المستوى '
                            '${NumberFormatter.toArabic(level)} · $stageLabel',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.black26,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildInfoStat(
                        'إجمالي المكافآت',
                        NumberFormatter.toArabic(total),
                      ),
                      _buildInfoStat(
                        'في المشهد 3D',
                        NumberFormatter.toArabic(
                          _animatedModels
                              .where((m) => m.type == type && !m.isDecor)
                              .length,
                        ),
                      ),
                      _buildInfoStat(
                        'زينة',
                        NumberFormatter.toArabic(decorCount),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildInfoStat(String title, String value) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Color(0xFFFFD700),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          title,
          style: const TextStyle(fontSize: 11, color: Colors.white60),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_firstFlutterFrameLogged) {
      _firstFlutterFrameLogged = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _logStartup('first_flutter_frame');
      });
    }
    final Widget scene = Builder(
      builder: (BuildContext context) {
        initSize(context);
        return _buildSceneWithOverlay(context);
      },
    );

    // كتبويب داخل الرئيسية: الرئيسية تملك الـScaffold والشريط السفلي، فإدخال
    // Scaffold آخر يضيف طبقة Material ويغيّر insets بلا داعٍ.
    if (widget.embedded) {
      return ColoredBox(color: const Color(0xFF071B12), child: scene);
    }

    return Scaffold(backgroundColor: const Color(0xFF071B12), body: scene);
  }

  Widget _buildSceneWithOverlay(BuildContext context) {
    if (_productionInitError != null) {
      return _buildProductionFailurePanel(_productionInitError!);
    }
    if (!_three3dRender.isInitialized) {
      return Container(
        color: const Color(0xFF071B12),
        child: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: Color(0xFFFFD700)),
              SizedBox(height: 16),
              Text(
                '🌿 جارٍ فتح أبواب جنتك النورانية...',
                textDirection: TextDirection.rtl,
                style: TextStyle(fontSize: 18, color: Color(0xFFFFD700)),
              ),
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final currentW = constraints.maxWidth;
        final currentH = constraints.maxHeight;
        _onResize(currentW, currentH);
        if (widget.prototypeMode) {
          return _buildPrototypeSceneLayout(currentW, currentH);
        }

        return Stack(
          children: [
            // 3D Canvas
            SizedBox(
              width: currentW,
              height: currentH,
              child: three_jsm.DomLikeListenable(
                key: _globalKey,
                builder: (BuildContext context) {
                  return Container(
                    width: currentW,
                    height: currentH,
                    color: const Color(0xFF071B12),
                    child: Builder(
                      builder: (BuildContext context) {
                        if (kIsWeb) {
                          return HtmlElementView(
                            viewType: _three3dRender.textureId!.toString(),
                          );
                        } else {
                          return Texture(textureId: _three3dRender.textureId!);
                        }
                      },
                    ),
                  );
                },
              ),
            ),

            // Production diagnostics: always visible in production mode and exposes the full footprint report.
            Positioned(
              top: 82,
              left: 8,
              child: SafeArea(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 370),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xF20A2118),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: const Color(0xFFB7D66B).withValues(alpha: 0.82),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(9, 6, 4, 6),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.bug_report_outlined, color: Color(0xFFFFD700), size: 16),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'التشخيص · GLB $_natureLoadSucceeded/$_natureLoadStarted · أخطاء $_natureLoadFailed',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                constraints: const BoxConstraints.tightFor(width: 30, height: 30),
                                padding: EdgeInsets.zero,
                                tooltip: 'نسخ تقرير التشخيص الكامل',
                                onPressed: () => Clipboard.setData(
                                  ClipboardData(text: _prototypeDiagnosticReport()),
                                ),
                                icon: const Icon(Icons.copy, color: Color(0xFFFFD700), size: 16),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                constraints: const BoxConstraints.tightFor(width: 30, height: 30),
                                padding: EdgeInsets.zero,
                                tooltip: _prototypeDiagnosticsExpanded ? 'طي التقرير' : 'عرض التقرير الكامل',
                                onPressed: () => setState(
                                  () => _prototypeDiagnosticsExpanded = !_prototypeDiagnosticsExpanded,
                                ),
                                icon: Icon(
                                  _prototypeDiagnosticsExpanded ? Icons.expand_less : Icons.expand_more,
                                  color: Colors.white,
                                  size: 18,
                                ),
                              ),
                            ],
                          ),
                          if (!_prototypeDiagnosticsExpanded)
                            SelectableText(
                              'PROD #$_productionBuildNumber · ${_productionCommit.length > 7 ? _productionCommit.substring(0, 7) : _productionCommit}\n$_groundCoverageStatus',
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(color: Color(0xFFE5F2C6), fontSize: 9, height: 1.25),
                            ),
                          if (_prototypeDiagnosticsExpanded)
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 220),
                              child: SingleChildScrollView(
                                child: SelectableText(
                                  _prototypeDiagnosticReport(),
                                  textDirection: TextDirection.ltr,
                                  style: const TextStyle(color: Colors.white70, fontSize: 9, height: 1.3),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Top Glassmorphic HUD
            SafeArea(
              child: Align(
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: _buildTopGlassBar(),
                ),
              ),
            ),

            // 🎬 بطاقة جولة الفردوس السينمائية — تطفو أسفل الشريط العلوي
            if (_isCinematicTour)
              SafeArea(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 76, 16, 0),
                    child: _buildCinematicTourPill(),
                  ),
                ),
              ),

            // 🧾 بطاقة فحص الموديل — تنزل من تحت الشريط العلوي
            if (_inspectedType != null)
              SafeArea(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 88, 16, 0),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 400),
                      child: _buildInspectCard(
                        type: _inspectedType!,
                        tier: _inspectedTier,
                        stage: _inspectedStage,
                        isDecor: _inspectedIsDecor,
                        expiresAt: _inspectedExpiresAt,
                      ),
                    ),
                  ),
                ),
              ),

            // 🌅 Day Phase Switcher (فجر / ظهيرة / ليل)
            SafeArea(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: _buildLightModePill(),
                ),
              ),
            ),

            // Bottom Controls & Filter Pills
            SafeArea(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: _buildBottomGlassPanel(),
                ),
              ),
            ),

            // 🚪 حاجب أول إقلاع: جزيرة مصغّرة تنمو مع الأصول بدل مؤشر جاف.
            if (!_gateDismissed)
              Positioned.fill(
                child: IgnorePointer(
                  ignoring: _sceneReady,
                  child: AnimatedOpacity(
                    opacity: _sceneReady ? 0.0 : 1.0,
                    duration: const Duration(milliseconds: 560),
                    curve: Curves.easeOut,
                    child: _buildBootGate(),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }


  /// Minimal test HUD for the isolated asset-free environment.
  Widget _buildProductionFailurePanel(String details) {
    return ColoredBox(
      color: const Color(0xFF071B12),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'PROD #$_productionBuildNumber · ${_productionCommit.length > 7 ? _productionCommit.substring(0, 7) : _productionCommit}',
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(color: Color(0xFFB7D66B), fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  const Icon(Icons.warning_amber_rounded, color: Color(0xFFFFD700), size: 42),
                  const SizedBox(height: 12),
                  const Text(
                    'تعذر تشغيل المشهد الإنتاجي',
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.rtl,
                    style: TextStyle(color: Color(0xFFFFD700), fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.center,
                    child: OutlinedButton.icon(
                      onPressed: () => Clipboard.setData(
                        ClipboardData(text: _prototypeDiagnosticReport()),
                      ),
                      icon: const Icon(Icons.copy, size: 16),
                      label: const Text('نسخ تقرير التشخيص الكامل'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFFFD700),
                        side: const BorderSide(color: Color(0x66FFD700)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'تم إيقاف شاشة البياض الصامت. تفاصيل الخطأ التقني:',
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.rtl,
                    style: TextStyle(color: Colors.white70, fontSize: 14),
                  ),
                  const SizedBox(height: 12),
                  SelectableText(
                    details,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(color: Colors.white, fontSize: 11, height: 1.35),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPrototypeSceneLayout(double width, double height) {
    return Stack(
      children: [
        SizedBox(
          width: width,
          height: height,
          child: three_jsm.DomLikeListenable(
            key: _globalKey,
            builder: (context) => Container(
              width: width,
              height: height,
              color: const Color(0xFF123D32),
              child: Builder(
                builder: (context) => kIsWeb
                    ? HtmlElementView(viewType: _three3dRender.textureId!.toString())
                    : Texture(textureId: _three3dRender.textureId!),
              ),
            ),
          ),
        ),
        if (_prototypeInitError != null)
          Positioned(
            top: 78,
            left: 12,
            right: 12,
            child: Align(
              alignment: Alignment.topCenter,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 760),
                decoration: BoxDecoration(
                  color: const Color(0xE8071B12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFFFFD700).withValues(alpha: 0.42),
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                child: Directionality(
                  textDirection: TextDirection.rtl,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.warning_amber_rounded,
                            color: Color(0xFFFFD700),
                            size: 17,
                          ),
                          const SizedBox(width: 7),
                          const Expanded(
                            child: Text(
                              'تعذر تشغيل WebGL',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints.tightFor(
                              width: 34,
                              height: 34,
                            ),
                            padding: EdgeInsets.zero,
                            tooltip: 'نسخ تفاصيل الخطأ كاملة',
                            onPressed: () {
                              Clipboard.setData(
                                ClipboardData(
                                  text: 'تعذر تشغيل مشهد WebGL\n$_prototypeInitError',
                                ),
                              );
                            },
                            icon: const Icon(
                              Icons.copy,
                              color: Color(0xFFFFD700),
                              size: 17,
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints.tightFor(
                              width: 34,
                              height: 34,
                            ),
                            padding: EdgeInsets.zero,
                            tooltip: _prototypeErrorExpanded
                                ? 'إخفاء التفاصيل'
                                : 'عرض تفاصيل الخطأ',
                            onPressed: () => setState(() {
                              _prototypeErrorExpanded = !_prototypeErrorExpanded;
                            }),
                            icon: Icon(
                              _prototypeErrorExpanded
                                  ? Icons.expand_less
                                  : Icons.expand_more,
                              color: Colors.white70,
                              size: 19,
                            ),
                          ),
                        ],
                      ),
                      if (!_prototypeErrorExpanded)
                        Align(
                          alignment: Alignment.centerRight,
                          child: Text(
                            _prototypeInitError!.split('\n').first,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 10,
                              
                            ),
                          ),
                        ),
                      if (_prototypeErrorExpanded)
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 190),
                          child: SingleChildScrollView(
                            child: SelectionArea(
                              child: SelectableText(
                                _prototypeInitError!,
                                textDirection: TextDirection.ltr,
                                textAlign: TextAlign.left,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  height: 1.35,
                                  
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          top: 76,
          right: 12,
          child: SafeArea(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xF20A2017),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFB7C96B).withValues(alpha: 0.65)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Directionality(
                    textDirection: TextDirection.rtl,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.bug_report_outlined, color: Color(0xFFFFD700), size: 16),
                            const SizedBox(width: 6),
                            Text(
                              'التشخيص · GLB $_natureLoadSucceeded/$_natureLoadStarted · أخطاء $_natureLoadFailed',
                              style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              constraints: const BoxConstraints.tightFor(width: 30, height: 30),
                              padding: EdgeInsets.zero,
                              tooltip: 'نسخ تقرير التشخيص',
                              onPressed: () => Clipboard.setData(ClipboardData(text: _prototypeDiagnosticReport())),
                              icon: const Icon(Icons.copy, color: Color(0xFFFFD700), size: 16),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              constraints: const BoxConstraints.tightFor(width: 30, height: 30),
                              padding: EdgeInsets.zero,
                              tooltip: _prototypeDiagnosticsExpanded ? 'طي السجل' : 'عرض السجل',
                              onPressed: () => setState(() => _prototypeDiagnosticsExpanded = !_prototypeDiagnosticsExpanded),
                              icon: Icon(_prototypeDiagnosticsExpanded ? Icons.expand_less : Icons.expand_more, color: Colors.white, size: 18),
                            ),
                          ],
                        ),
                        if (_prototypeDiagnosticsExpanded)
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 190),
                            child: SingleChildScrollView(
                              child: SelectableText(
                                _prototypeDiagnosticReport(),
                                textDirection: TextDirection.ltr,
                                style: const TextStyle(color: Colors.white70, fontSize: 9, height: 1.3),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: const Color(0xFF0D2818).withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: const Color(0xFFFFD700).withValues(alpha: 0.5)),
                ),
                child: Directionality(
                  textDirection: TextDirection.rtl,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.arrow_back, color: Colors.white),
                      ),
                      const SizedBox(width: 6),
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('الجنة الجديدة', style: TextStyle(color: Color(0xFFFFD700), fontWeight: FontWeight.bold, fontSize: 16)),
                          Text('نموذج إجرائي تجريبي · بدون أصول خارجية', style: TextStyle(color: Colors.white70, fontSize: 10)),
                        ],
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'إعادة ضبط الكاميرا',
                        onPressed: _resetPrototypeCamera,
                        icon: const Icon(Icons.center_focus_strong, color: Color(0xFFFFD700)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        // Temporary build marker: remove after the WebGL issue is resolved.
        SafeArea(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 66),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFF0D2818).withValues(alpha: 0.82),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFFD700).withValues(alpha: 0.28)),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  child: Text(
                    _prototypeBuildLabel(),
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(color: Colors.white70, fontSize: 9),
                  ),
                ),
              ),
            ),
          ),
        ),
        SafeArea(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: const Color(0xFF0D2818).withValues(alpha: 0.88),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.white24),
                ),
                child: const Text(
                  'إصبع واحد: تحريك · إصبعان: دوران وتقريب',
                  textDirection: TextDirection.rtl,
                  style: TextStyle(color: Colors.white, fontSize: 11),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _resetPrototypeCamera() {
    _setPrototypeHomeCamera();
    _camera.lookAt(_controls.target);
    _controls.update();
  }

  /// 🚪 حاجب أول إقلاع (9.5): جزيرة مصغّرة تنمو مع الأصول.
  ///
  /// الحاجب يبقى **داخل `Stack` المشهد** لا Route ولا شيت (B3): أي حجب لبناء
  /// `DomLikeListenable` يرمي في `OrbitControls` ويترك المشهد أسود. والنمو
  /// مقود بـ`_assetsDone / _assetsTotal` نفسه لا بمؤقّت منفصل، فلا يكذب أبدًا
  /// عن تقدّم التحميل.
  Widget _buildBootGate() {
    final double progress = _assetsTotal == 0
        ? 0.0
        : (_assetsDone / _assetsTotal).clamp(0.0, 1.0);
    final ParadiseStage stage = paradiseStageFor(progress);

    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -0.18),
          radius: 1.05,
          colors: <Color>[
            Color(0xFF103A2A),
            Color(0xFF071B12),
            Color(0xFF04120C),
          ],
          stops: <double>[0.0, 0.62, 1.0],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            // قفزات العدّاد خشنة (٦ وحدات)، فالتحريك الناعم هو ما يجعل
            // الجزيرة تنمو بدل أن تقفز.
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0.0, end: progress),
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeOutCubic,
              builder: (BuildContext context, double value, Widget? child) {
                return ParadiseLoader(progress: value, size: 200);
              },
            ),
            const SizedBox(height: 12),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 340),
              child: Text(
                stage.label,
                key: ValueKey<ParadiseStage>(stage),
                textDirection: TextDirection.rtl,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.2,
                  color: Color(0xFFB9E4C8),
                ),
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              '🌿 جارٍ فتح أبواب جنتك النورانية...',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: Color(0xFFFFD700),
              ),
            ),
            if (_assetsTotal > 0) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                '${NumberFormatter.toArabic(_assetsDone)} / '
                '${NumberFormatter.toArabic(_assetsTotal)}',
                textDirection: TextDirection.rtl,
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.white.withValues(alpha: 0.50),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// 🌅 زر إضاءة اليوم: تلقائي (يتبع الساعة) ← فجر ← ظهيرة ← ليل.
  Widget _buildLightModePill() {
    final DayLightMode mode = _lightMode;
    final double hour = _currentHour();
    final IconData icon = mode.isAuto ? modeAtHour(hour).icon : mode.icon;
    final Color accent = mode.isAuto ? modeAtHour(hour).accent : mode.accent;
    final String label = mode.isAuto ? 'تلقائي' : mode.label;
    final String? subLabel = mode.isAuto ? periodLabelAtHour(hour) : null;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: InkWell(
        onTap: _cycleLightMode,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: const Color(0xFF0D2818).withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: accent.withValues(alpha: 0.45), width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 19, color: accent),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: accent,
                ),
              ),
              if (subLabel != null) ...[
                const SizedBox(height: 1),
                Text(
                  subLabel,
                  style: TextStyle(
                    fontSize: 8.5,
                    color: accent.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopGlassBar() {
    final permanent = _animatedModels.where((m) => !m.isDecor).length;
    final decor = _animatedModels.where((m) => m.isDecor).length;
    final rewards = _earnedByType.values.fold<int>(0, (a, b) => a + b);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF0D2818).withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: const Color(0xFFFFD700).withValues(alpha: 0.25),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Row(
          children: [
            IconButton(
              icon: const Icon(
                Icons.arrow_forward_ios,
                color: Colors.white70,
                size: 18,
              ),
              onPressed: () {
                if (widget.embedded) {
                  widget.onExit?.call();
                } else {
                  Navigator.pop(context);
                }
              },
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'جنتي',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFFFD700),
                    ),
                  ),
                  Text(
                    '${NumberFormatter.toArabic(rewards)} مكافأة · '
                    '${NumberFormatter.toArabic(permanent)} غرسة · '
                    '${NumberFormatter.toArabic(decor)} زينة',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white.withValues(alpha: 0.75),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: _soundEnabled
                  ? 'كتم الأجواء الروحانية'
                  : 'تشغيل الأجواء الروحانية',
              icon: Icon(
                _soundEnabled ? Icons.volume_up : Icons.volume_off,
                color: _soundEnabled ? const Color(0xFFFFD700) : Colors.white54,
                size: 20,
              ),
              onPressed: () {
                setState(() {
                  _soundEnabled = !_soundEnabled;
                  SpiritualAudioService().toggle();
                });
              },
            ),
            IconButton(
              tooltip: _autoRotate ? 'إيقاف الدوران' : 'تشغيل الدوران',
              icon: Icon(
                _autoRotate ? Icons.sync : Icons.sync_disabled,
                color: _autoRotate ? const Color(0xFFFFD700) : Colors.white54,
                size: 20,
              ),
              onPressed: () => setState(() => _autoRotate = !_autoRotate),
            ),
            IconButton(
              tooltip: _isCinematicTour
                  ? 'إيقاف جولة الفردوس'
                  : 'جولة الفردوس السينمائية 🎬',
              icon: Icon(
                _isCinematicTour ? Icons.videocam : Icons.videocam_outlined,
                color: _isCinematicTour
                    ? const Color(0xFFFFD700)
                    : Colors.white70,
                size: 20,
              ),
              onPressed: _toggleCinematicTour,
            ),
            IconButton(
              tooltip: 'إعادة ضبط المنظور الآيزومتري',
              icon: const Icon(
                Icons.center_focus_strong,
                color: Color(0xFFFFD700),
                size: 20,
              ),
              onPressed: _resetCamera,
            ),
          ],
        ),
      ),
    );
  }

  /// 🎬 بطاقة تحليق جولة الفردوس السينمائية
  Widget _buildCinematicTourPill() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF0D2818).withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: const Color(0xFFFFD700).withValues(alpha: 0.45),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFFFD700).withValues(alpha: 0.20),
            blurRadius: 18,
            spreadRadius: 1,
            offset: const Offset(0, 4),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.6),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFFFFD700).withValues(alpha: 0.2),
              ),
              child: const Icon(
                Icons.videocam_rounded,
                color: Color(0xFFFFD700),
                size: 18,
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'جولة الفردوس',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFFFD700),
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${_currentWaypointIndex + 1} / ${_tourWaypoints.length}',
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                ValueListenableBuilder<String>(
                  valueListenable: _tourLabelNotifier,
                  builder: (_, label, child) => Text(
                    label,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 14),
            GestureDetector(
              onTap: _stopCinematicTour,
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.12),
                ),
                child: const Icon(
                  Icons.close_rounded,
                  color: Colors.white70,
                  size: 16,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomGlassPanel() {
    final decorCount = _animatedModels.where((m) => m.isDecor).length;
    final decorHours = (_decorRemaining.inMinutes / 60).ceil();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_terrainEditMode) ...[_buildTerrainEditorPanel(), const SizedBox(height: 8)],
        // Category Pills
        SizedBox(
          height: 42,
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: RewardType.values.map((type) {
                final count = _earnedByType[type] ?? 0;
                final isSelected = _selectedFilter == type;
                return Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: InkWell(
                    onTap: () {
                      setState(() {
                        _selectedFilter = isSelected ? null : type;
                      });
                      if (isSelected) {
                        _showRewardInfoModal(type);
                      }
                    },
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? const Color(0xFFFFD700).withValues(alpha: 0.25)
                            : const Color(0xFF0D2818).withValues(alpha: 0.8),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isSelected
                              ? const Color(0xFFFFD700)
                              : const Color(0xFFFFD700).withValues(alpha: 0.15),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Image.asset(
                            GardenAssets.getIconAsset(type),
                            width: 18,
                            height: 18,
                            fit: BoxFit.contain,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${type.displayName} (${NumberFormatter.toArabic(count)})',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: isSelected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              color: isSelected
                                  ? const Color(0xFFFFD700)
                                  : Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Action Toolbar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFF0D2818).withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: const Color(0xFFFFD700).withValues(alpha: 0.2),
              width: 0.8,
            ),
          ),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: () => setState(() {
                    _terrainEditMode = !_terrainEditMode;
                    _terrainPointerActive = false;
                    _terrainStrokePoints.clear();
                    _controls.enabled = true;
                  }),
                  icon: Icon(Icons.terrain, size: 16, color: _terrainEditMode ? const Color(0xFFB7D66B) : const Color(0xFFFFD700)),
                  label: Text(_terrainEditMode ? 'إغلاق تشكيل الأرض' : 'تشكيل الأرض', style: const TextStyle(fontSize: 12, color: Color(0xFFFFD700))),
                  style: OutlinedButton.styleFrom(side: BorderSide(color: const Color(0xFFB7D66B).withValues(alpha: 0.55)), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                ),
                ElevatedButton.icon(
                  onPressed: _plantSingleDecor,
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text(
                    'اغرس زينة',
                    style: TextStyle(fontSize: 12),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2E7D32),
                    foregroundColor: const Color(0xFFFFD700),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _decorCycleActive ? null : _plantDecorSet,
                  icon: Icon(
                    Icons.auto_awesome,
                    size: 15,
                    color: _decorCycleActive
                        ? Colors.white38
                        : const Color(0xFFFFD700),
                  ),
                  label: Text(
                    _decorCycleActive
                        ? 'الزينة ${NumberFormatter.toArabic(decorHours)}س'
                        : 'زينة ٢٤س',
                    style: TextStyle(
                      fontSize: 12,
                      color: _decorCycleActive
                          ? Colors.white38
                          : const Color(0xFFFFD700),
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(
                      color: const Color(
                        0xFFFFD700,
                      ).withValues(alpha: _decorCycleActive ? 0.15 : 0.45),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
                if (_animatedModels.isNotEmpty)
                  Tooltip(
                    message:
                        'ضغطة: آخر زينة في الجلسة\nضغط مطوّل: حذف آخر مكافأة نهائيًا',
                    child: InkWell(
                      onTap: _undoLastDecor,
                      onLongPress: _confirmPermanentUndo,
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.undo,
                              size: 16,
                              color: Colors.red.shade300,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'تراجع',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.red.shade300,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                InkWell(
                  onTap: _openDecorBoard,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 6,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.timer_outlined,
                          size: 14,
                          color: Color(0xFFFFD54F),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'زينة الجنة (${NumberFormatter.toArabic(decorCount)})',
                          style: const TextStyle(
                            fontSize: 10,
                            color: Color(0xFFFFD54F),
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
      ],
    );
  }

  /// صياغة الوقت المتبقي للزينة بصيغة قصيرة («٣ س ١٢ د» أو «٤٥ د»).
  String _formatDecorLeft(Duration left) {
    final h = left.inHours;
    final m = left.inMinutes % 60;
    if (h > 0) {
      return '${NumberFormatter.toArabic(h)} س ${NumberFormatter.toArabic(m)} د';
    }
    return '${NumberFormatter.toArabic(m)} د';
  }

  /// يزيل الزينة الترحيبية (بلا انتهاء) للنوع قبل زرع زينة حقيقية مكانها،
  /// حتى لا يظهر نوعان من نفس الموديل في نفس الوقت.
  void _dropWelcomeDecorOf(RewardType type) {
    final welcome = _animatedModels
        .where((m) => m.isDecor && m.type == type && m.expiresAt == null)
        .toList();
    for (final m in welcome) {
      _removeModel(m);
    }
  }

  /// يغرس زينة واحدة من النوع المحدد بمرتبة ومرحلة عشوائية لمدة ٢٤ ساعة.
  /// النوع الواحد لا يُكرَّر قبل انتهاء دورته.
  void _plantSingleDecor() {
    final type = _selectedFilter ?? RewardType.palmTree;
    final active = _activeDecorOf(type);
    if (active != null) {
      final left = DateTime.fromMillisecondsSinceEpoch(
        active.expiresAt!,
      ).difference(DateTime.now());
      _toast(
        'زينة ${type.displayName} مزروعة بالفعل · باقي ${_formatDecorLeft(left)}',
      );
      return;
    }

    _dropWelcomeDecorOf(type);
    final tier = 1 + _rng.nextInt(5);
    final stage = _rng.nextInt(3);
    final pos = addModelAt(
      type: type,
      tier: tier,
      stage: stage,
      scaleMultiplier: modelScaleForStage(tier, stage),
      tint: modelTintForStage(tier, stage),
      isDecor: true,
      expiresAt: DateTime.now().add(_kDecorLifetime).millisecondsSinceEpoch,
      reveal: true,
    );
    if (pos == null) return;
    setState(() {});
    _toast(
      'زينة ${type.displayName} لمدة ٢٤ ساعة · المرتبة '
      '${NumberFormatter.toArabic(tier)}',
    );
  }

  /// يمنح زينة الدورة: نموذج واحد لكل نوع بمرحلة عشوائية، لمدة ٢٤ ساعة.
  /// يملأ الأنواع الناقصة فقط، فلا يكرر نوعًا ما زال مزروعًا.
  void _plantDecorSet() {
    final missing = RewardType.values
        .where((t) => !_decorActiveFor(t))
        .toList();
    if (missing.isEmpty) {
      _toast('كل الأنواع لديها زينة نشطة — انتظر انتهاء المؤقت');
      return;
    }
    final expiresAt = DateTime.now()
        .add(_kDecorLifetime)
        .millisecondsSinceEpoch;
    var added = 0;
    for (final type in missing) {
      _dropWelcomeDecorOf(type);
      final tier = 1 + _rng.nextInt(5);
      final stage = _rng.nextInt(3);
      final pos = addModelAt(
        type: type,
        tier: tier,
        stage: stage,
        scaleMultiplier: modelScaleForStage(tier, stage),
        tint: modelTintForStage(tier, stage),
        isDecor: true,
        expiresAt: expiresAt,
        persist: false,
      );
      if (pos != null) added++;
    }
    if (added == 0) return;
    _writeSaved();
    setState(() {});
    _toast('وُزّعت ${NumberFormatter.toArabic(added)} زينة لمدة ٢٤ ساعة');
  }

  /// حالة كل نوع كما تعرضها لوحة الزينة (تُقرأ لحظيًا كل ثانية).
  _DecorSlot _decorSlotOf(RewardType type) {
    final m = _activeDecorOf(type);
    return _DecorSlot(
      type: type,
      tier: m?.tier,
      stage: m?.stage,
      expiresAt: m?.expiresAt,
    );
  }

  void _openDecorBoard() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _DecorBoard(
        slots: () => [for (final t in RewardType.values) _decorSlotOf(t)],
        onPlant: (type) {
          _selectedFilter = type;
          _plantSingleDecor();
        },
        onPlantAll: _plantDecorSet,
      ),
    );
  }

  /// Captures device limits when the isolated prototype fails on WebGL.
  /// Diagnostic only: it preserves and reports the original rendering error.
  String _prototypeWebGlDiagnostics(dynamic gl) {
    final values = <String>[];
    void read(String label, int parameter) {
      try {
        values.add('$label=${gl.getParameter(parameter)}');
      } catch (error) {
        values.add('$label=<unavailable: $error>');
      }
    }

    try {
      values.add('contextLost=${gl.isContextLost()}');
    } catch (error) {
      values.add('contextLost=<unavailable: $error>');
    }
    read('version', 0x1F02);
    read('vendor', 0x1F00);
    read('renderer', 0x1F01);
    read('maxVertexUniformVectors', 0x8DFB);
    read('maxFragmentUniformVectors', 0x8DFD);
    read('maxTextureSize', 0x0D33);
    try {
      values.add('contextAttributes=${gl.getContextAttributes()}');
    } catch (error) {
      values.add('contextAttributes=<unavailable: $error>');
    }
    try {
      values.add('glError=0x${(gl.getError() as int).toRadixString(16)}');
    } catch (error) {
      values.add('glError=<unavailable: $error>');
    }
    return values.join(' | ');
  }

  void render() {
    final gl = _three3dRender.gl;
    if (widget.prototypeMode) {
      if (_prototypeRenderFailed) return;
      var renderStage = 'renderer.render';
      try {
        _renderer!.render(_scene, _camera);
        renderStage = 'gl.flush';
        gl.flush();
        if (!kIsWeb) {
          renderStage = 'updateTexture';
          _three3dRender.updateTexture(_sourceTexture);
        }
      } catch (error, stackTrace) {
        _prototypeRenderFailed = true;
        debugPrint('🔴 prototype first-frame render failed at $renderStage: $error');
        debugPrintStack(stackTrace: stackTrace);
        final fullTrace = stackTrace.toString().trim();
        final glDiagnostics = _prototypeWebGlDiagnostics(gl);
        debugPrint('🔎 prototype WebGL diagnostics: $glDiagnostics');
        if (mounted) {
          setState(() {
            _prototypeInitError =
                'فشل أول إطار رسم [$renderStage]: $error\n'
                '$glDiagnostics\n$fullTrace';
          });
        }
      }
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    _frameCount++;

    // الساعة المشتركة للشادرات المثبَّتة على النخيل والشجر. تُحدَّث قبل
    // `_renderer!.render` فتُرفع مع بقية الـuniforms في نفس الإطار.
    final sceneSeconds = (now - _swayClockOriginMs) / 1000.0;
    _swayClock['value'] = sceneSeconds;
    // ماء النهر والشلال والرغوة: نفس الساعة (لا طابع Unix: float32 يتجمّد).
    _celestialRiver?.update(sceneSeconds);

    // 0. تحليق الكاميرا إلى غرسة غُرست خارج الكادر. الهدف والكاميرا يُزاحان
    //    بنفس المقدار، فتبقى المسافة والاتجاه كما هما وينتقل النظر وحده.
    if (_flyTarget != null &&
        _flyOriginTarget != null &&
        _flyCameraFrom != null) {
      final t = ((now - _flyStartMs) / _kFlyMs).clamp(0.0, 1.0);
      final double ease = t < 0.5
          ? 2 * t * t
          : 1 - 2 * (1 - t) * (1 - t); // easeInOutQuad
      final from = _flyOriginTarget!;
      final to = _flyTarget!;
      final cam = _flyCameraFrom!;
      final dx = (to.x - from.x) * ease;
      final dy = (to.y - from.y) * ease;
      final dz = (to.z - from.z) * ease;
      _controls.target.set(from.x + dx, from.y + dy, from.z + dz);
      _camera.position.set(cam.x + dx, cam.y + dy, cam.z + dz);
      _camera.lookAt(_controls.target);
      if (t >= 1.0) {
        _flyTarget = null;
        _flyOriginTarget = null;
        _flyCameraFrom = null;
      }
    }

    // 0.1 جولة الفردوس السينمائية: تحليق انسيابي بطيء بين المعالم المباركة
    if (_isCinematicTour && _tourWaypoints.isNotEmpty) {
      final elapsed = now - _tourSegmentStartMs;
      final t = (elapsed / _kCinematicSegmentMs).clamp(0.0, 1.0);
      // منحنى انسيابي هادئ easeInOutCubic
      final double ease = t < 0.5
          ? 4 * t * t * t
          : 1 - pow(-2 * t + 2, 3) / 2;

      final fromWp = _tourWaypoints[_currentWaypointIndex];
      final toIndex = (_currentWaypointIndex + 1) % _tourWaypoints.length;
      final toWp = _tourWaypoints[toIndex];

      final camX = fromWp.cameraPos.x + (toWp.cameraPos.x - fromWp.cameraPos.x) * ease;
      final camY = fromWp.cameraPos.y + (toWp.cameraPos.y - fromWp.cameraPos.y) * ease;
      final camZ = fromWp.cameraPos.z + (toWp.cameraPos.z - fromWp.cameraPos.z) * ease;

      final targetX = fromWp.lookTarget.x + (toWp.lookTarget.x - fromWp.lookTarget.x) * ease;
      final targetY = fromWp.lookTarget.y + (toWp.lookTarget.y - fromWp.lookTarget.y) * ease;
      final targetZ = fromWp.lookTarget.z + (toWp.lookTarget.z - fromWp.lookTarget.z) * ease;

      _camera.position.set(camX, camY, camZ);
      _controls.target.set(targetX, targetY, targetZ);
      _camera.lookAt(_controls.target);

      if (t >= 1.0) {
        if (toIndex == 0) {
          // اكتملت دورة المعالم وعادت إلى الأفق العام
          _stopCinematicTour();
        } else {
          _currentWaypointIndex = toIndex;
          _tourSegmentStartMs = now;
          // ValueNotifier يُحدّث الـLabel بدون setState كامل → لا يعيد بناء كل الشاشة
          _tourLabelNotifier.value = toWp.label;
        }
      }
    }

    // 1. Model Growth Animation
    for (final am in _animatedModels) {
      final elapsed = now - am.bornAt;
      final t = (elapsed / 620.0).clamp(0.0, 1.0);
      // نمو مرن (easeOutBack): يتجاوز الحجم النهائي قليلًا ثم يستقر عليه،
      // فيبدو كأن الغرسة «تنبت» بدل أن تتمدد بخط مستقيم.
      const c1 = 1.70158;
      const c3 = c1 + 1.0;
      final u = t - 1.0;
      final eased = 1.0 + c3 * u * u * u + c1 * u * u;
      final s = 0.2 + eased * 0.8;
      am.mesh.scale.set(s, s, s);

      // حلقة الزينة تدور ببطء حول الغرسة، فتظل علامة حيّة بلا ضجيج.
      final ring = am.decorRing;
      if (ring != null) ring.rotation.z += 0.004;
    }

    // 2. Distant archipelago: imperceptibly slow axial drift (0.2–0.8 rpm).
    for (var i = 0; i < _floatingIslets.length; i++) {
      _floatingIslets[i].rotation.y += _floatingIsletSpeeds[i];
    }

    // 3. Clouds Drifting
    for (int i = 0; i < _clouds.length; i++) {
      final cloud = _clouds[i];
      cloud.position.x += 0.035 * (1 + (i % 2) * 0.4);
      if (cloud.position.x > 300) {
        cloud.position.x = -300;
      }
    }

    // 3. Fluttering Falling Leaves & Petals in the Wind
    for (int l = 0; l < _fallingLeavesGroup.children.length; l++) {
      if (l < _leafVelocities.length) {
        final leaf = _fallingLeavesGroup.children[l];
        final vel = _leafVelocities[l];
        leaf.position.x += vel.x;
        leaf.position.y += vel.y + 0.008 * sin(_frameCount * 0.06 + l);
        leaf.position.z += vel.z;

        leaf.rotation.x += 0.03;
        leaf.rotation.y += 0.02;
        leaf.rotation.z += 0.015;

        // Reset if it hits ground or bounds
        if (leaf.position.y < 0.2 ||
            leaf.position.x > 80 ||
            leaf.position.z > 60) {
          leaf.position.set(
            -70 + _rng.nextDouble() * 40.0,
            18.0 + _rng.nextDouble() * 12.0,
            -50 + _rng.nextDouble() * 40.0,
          );
        }
      }
    }

    // 4. Floating Light Particles
    for (int i = 0; i < _particlesGroup.children.length; i++) {
      if (i < _particleInitialY.length && i < _particleSpeeds.length) {
        final p = _particlesGroup.children[i];
        final initY = _particleInitialY[i];
        final speed = _particleSpeeds[i];
        p.position.y = initY + sin(_frameCount * speed + i) * 1.5;
        p.position.x += 0.01 * sin(_frameCount * 0.02 + i);
      }
    }

    // 5. White Doves Flapping
    for (int b = 0; b < _birdsGroup.children.length; b++) {
      final bird = _birdsGroup.children[b];
      bird.position.x += 0.07;
      bird.position.z += 0.03 * sin(_frameCount * 0.03 + b);
      if (bird.position.x > 140) bird.position.x = -140;

      if (bird.children.length >= 2) {
        final flap = sin(_frameCount * 0.25 + b) * 0.4;
        bird.children[0].rotation.z = flap;
        bird.children[1].rotation.z = -flap;
      }
    }

    // 6. 🌅 دورة إضاءة اليوم: انسياب التبديل اليدوي، أو تحديث تلقائي مُخفَّف
    //    (كل [kAutoRefreshFrames] إطارًا ≈ نصف ثانية — بلا فرق بصري وكلفة ~صفر)
    if (_tweenTo != null) {
      _advanceTransition();
    } else if (_lightMode.isAuto && _frameCount % kAutoRefreshFrames == 0) {
      _applySpec(_targetSpec());
    }

    // 7. Starfield Twinkle (يتلألأ كلما ظهرت النجوم)
    if (_starBaseOpacity > 0.0 && _starMat != null) {
      final double pulse =
          starField.twinkleBase +
          starField.twinkleAmplitude *
              sin(_frameCount * starField.twinkleSpeed);
      _starMat!.opacity = _starBaseOpacity * pulse;
      _starHaloMat?.opacity =
          _starBaseOpacity * starField.haloOpacityRatio * pulse;
    }

    // 8. وميض الترقية الذهبي
    for (var i = _goldBursts.length - 1; i >= 0; i--) {
      final burst = _goldBursts[i];
      final t = (now - burst.bornAt) / 1400.0;
      if (t >= 1.0) {
        _scene.remove(burst.group);
        _goldBursts.removeAt(i);
        continue;
      }
      for (var k = 0; k < burst.group.children.length; k++) {
        final particle = burst.group.children[k];
        final v = burst.velocities[k];
        particle.position.x += v.x;
        particle.position.y += v.y;
        particle.position.z += v.z;
        // جذب خفيف يُبطئ الصعود، وتباعد يمنع التكتل في خط واحد.
        v.y -= 0.004;
        v.x *= 0.985;
        v.z *= 0.985;
      }
      final fade = 1.0 - t;
      burst.material.opacity = 0.95 * fade * fade;
    }

    _renderer!.render(_scene, _camera);
    gl.flush();
    if (!kIsWeb) {
      _three3dRender.updateTexture(_sourceTexture);
    }
  }

  void initRenderer() {
    Map<String, dynamic> options = {
      "width": _width,
      "height": _height,
      "gl": _three3dRender.gl,
      "antialias": true,
      "canvas": _three3dRender.element,
    };
    _renderer = three.WebGLRenderer(options);
    _renderer!.setPixelRatio(_dpr);
    _renderer!.setSize(_width, _height, false);
    _renderer!.shadowMap.enabled = false;

    if (!kIsWeb) {
      var pars = three.WebGLRenderTargetOptions({
        "minFilter": three.LinearFilter,
        "magFilter": three.LinearFilter,
        "format": three.RGBAFormat,
      });
      _renderTarget = three.WebGLRenderTarget(
        (_width * _dpr).toInt(),
        (_height * _dpr).toInt(),
        pars,
      );
      // رفع أداء المشهد على هواتف الفئات الاقتصادية (Adreno 610 / Mali-G52):
      // إلغاء كلفة الـ MSAA resolve الباهظة في كل إطار لمنح سلاسة 60 إطار كاملة.
      _renderTarget.samples = 0;
      _renderer!.setRenderTarget(_renderTarget);
      _sourceTexture = _renderer!.getRenderTargetGLTexture(_renderTarget);
    }
  }

  void initScene() {
    _logStartup('init_scene:start');
    final rendererWatch = Stopwatch()..start();
    initRenderer();
    _logStartup('renderer_init:' +
        rendererWatch.elapsedMilliseconds.toString() + 'ms');
    initPage();
  }

  void initPage() {
    final pageWatch = Stopwatch()..start();
    _logStartup('init_page:start');
    _scene = three.Scene();
    // كائنان ثابتان تُعدَّل قيمهما مع دورة اليوم (بلا إعادة إنشاء)
    _bgColor = three.Color(0x134C37);
    _scene.background = _bgColor;
    // الضباب كان يبدأ عند ١٥٠ لحجب حدّ الأرض المسطّحة. الأرض الآن جزيرة
    // والحدّ هو ما نريد رؤيته: عند ١٥٠ كان نصف الجزيرة البعيد يذوب في لون
    // الخلفية نفسه، فيختفي الجرف وتُقرأ الجزيرة بقعة خضراء. ٤٠٠ تُبقي الحافة
    // واضحة من كادر الافتتاح، و١٠٠٠ تترك الجزر الطافية عند أقصى تصغير (٣٤٠)
    // شبه صافية.
    _fog = three.Fog(0x134C37, 400, 1000);
    _scene.fog = _fog;

    // نصف قطر رؤية أوسع: الرأسي ٥٦ على الهاتف حتى لا يضيق الكادر، والأفقي ٤٤
    // على سطح المكتب — نفس قاعدة [_onResize] حتى لا يتغيّر الكادر عند أول إطار.
    final double fov = _width < _height ? 56.0 : 44.0;
    _camera = three.PerspectiveCamera(fov, _width / _height, 0.1, 1600);
    _camera.position.set(_kHomeX, _kHomeY, _kHomeZ);
    _camera.lookAt(three.Vector3(_kHomeTargetX, _kHomeTargetY, _kHomeTargetZ));

    _controls = three_jsm.OrbitControls(_camera, _globalKey);
    _controls.enableDamping = true;
    _controls.dampingFactor = 0.08;
    _controls.minDistance = 18;
    _controls.maxDistance = 400;
    // ٨٥° تقريبًا: تسمح بالنزول إلى مستوى الأرض تقريبًا بدل التوقف عند ٧٢°.
    _controls.maxPolarAngle = 1.483;
    _controls.panSpeed = 1.25;
    _controls.screenSpacePanning = true;
    _controls.rotateSpeed = 0.85;
    // السحب الأساسي (فأرة يسار / إصبع واحد) = تحريك، لا دوران حول نقطة ثابتة.
    // التدوير يبقى على الفأرة اليمنى، وإيماءة الإصبعين تُعالج في
    // `_moveTwoFinger`: يمين/شمال دوران، أعلى/أسفل تقريب وإبعاد. لذلك لا نُعطي
    // OrbitControls خريطة TWO، وإلا دوّر بأي اتجاه ونافس معالجتنا.
    _controls.mouseButtons = {
      'LEFT': three.MOUSE.PAN,
      'MIDDLE': three.MOUSE.DOLLY,
      'RIGHT': three.MOUSE.ROTATE,
    };
    _controls.touches = {'ONE': three.TOUCH.PAN};
    _controls.target.set(_kHomeTargetX, _kHomeTargetY, _kHomeTargetZ);

    if (widget.prototypeMode) {
      // Fit the full island width to the actual viewport instead of using a
      // fixed camera distance that crops the island on narrow phone screens.
      _setPrototypeHomeCamera();
      _controls.minDistance = 35;
      _controls.maxDistance = 520;
      // Preserve the intended one-finger move / two-finger orbit controls.
      _controls.enablePan = true;
      _scene.add(three.AmbientLight(0xB5D0B0, 0.72));
      final keyLight = three.DirectionalLight(0xFFE6A8, 1.05)
        ..position.set(65, 100, 35);
      _scene.add(keyLight);
      final fillLight = three.DirectionalLight(0x477D68, 0.22)
        ..position.set(-70, 35, -60);
      _scene.add(fillLight);
      final prototypeRoot = ProceduralParadisePrototype.buildTerrainEnginePreview();
      _scene.add(prototypeRoot);
      debugPrint('TERRAIN ENGINE PREVIEW | independent core mesh + boundary-derived cliff | legacy meadow and production data untouched');
      _loaded = true;
      setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) => _bindScenePointer());
      animate();
      return;
    }

    // مصادر الإضاءة — تُنشأ مرة واحدة (بقيم الظهيرة الأصلية) ثم تُعدَّل قيمها
    // مع دورة اليوم في [_applySpec] بلا حذف/إضافة.
    _ambientLight = three.AmbientLight(0x4A6B56, 0.55);
    _scene.add(_ambientLight!);

    _sunLight = three.DirectionalLight(0xFFE082, 1.35);
    _sunLight!.position.set(55, 90, 45);
    _scene.add(_sunLight!);

    _fillLight = three.DirectionalLight(0x388E3C, 0.40);
    _fillLight!.position.set(-50, 30, -40);
    _scene.add(_fillLight!);

    // ارتداد السحاب: من الأسفل إلى الأعلى، بارد، فلا يلمس المرج (يواجه السماء)
    // ويُظهر حصى الجرف الذي يقع ظلّه في الجهة المقابلة للشمس.
    _underLight = three.DirectionalLight(0x9DB2C4, 0.62);
    _underLight!.position.set(26, -70, 44);
    _scene.add(_underLight!);
    _underLightB = three.DirectionalLight(0x9DB2C4, 0.62);
    _underLightB!.position.set(-30, -70, -46);
    _scene.add(_underLightB!);

    _buildAtmosphere();
    _logStartup('atmosphere:sync_done');
    final terrainDispatchWatch = Stopwatch()..start();
    _buildSculptedTerrain();
    _logStartup('terrain_dispatch:' +
        terrainDispatchWatch.elapsedMilliseconds.toString() + 'ms');
    // شبكة أمان: أصل معلّق (شبكة بطيئة أو ملف مفقود) لا يحقّ له حجب الجنة.
    Future.delayed(const Duration(seconds: 25), () {
      if (!_sceneReady && !_disposed) {
        debugPrint('⚠️ scene gate timeout: $_assetsDone/$_assetsTotal');
        _markSceneReady();
      }
    });
    if (_assetsTotal == 0) _markSceneReady();
    _buildLightParticlesAndWildlife();

    // 🌅 إضاءة اللحظة الحالية (تلقائي حسب ساعة الجهاز، أو وضع ثابت محفوظ)
    _applySpec(_targetSpec());

    final saved = List<_SavedEntry>.of(_savedEntries);
    _savedEntries.clear();
    for (final e in saved) {
      addModelAt(
        type: e.type,
        tier: e.tier,
        stage: e.stage,
        scaleMultiplier: modelScaleForStage(e.tier, e.stage),
        tint: modelTintForStage(e.tier, e.stage),
        x: e.x,
        z: e.z,
        y: e.y,
        isDecor: e.isDecor,
        expiresAt: e.expiresAt,
        persist: false,
        ignoreCap: true,
        savedEntry: e,
      );
    }

    // السلّم هو مصدر الحقيقة: عدد المكافآت يحدد ما يُعرض الآن.
    _applyEvolution(notify: false);

    // أول فتح فقط: ثلاث غرسات عرضية بدل حديقة فارغة. ليست مكافآت ولا تُحفظ
    // كدائمة، وتُعامل كزينة حتى لا تختلط بعدّاد النماء. بلا انتهاء حتى لا
    // تحجب دورة الزينة الأولى.
    if (_animatedModels.isEmpty) {
      for (final type in [
        RewardType.palmTree,
        RewardType.tree,
        RewardType.treasure,
      ]) {
        addModelAt(
          type: type,
          tier: 1,
          isDecor: true,
          persist: false,
          track: false,
        );
      }
    }

    _loaded = true;
    setState(() {});
    // بعد أول إطار يكون [DomLikeListenable] قد بُني، فتصبح أحداثه متاحة.
    WidgetsBinding.instance.addPostFrameCallback((_) => _bindScenePointer());
    animate();
    _logStartup('init_page:sync_done:' +
        pageWatch.elapsedMilliseconds.toString() + 'ms');
  }

  void animate() {
    if (!mounted || _disposed || _prototypeRenderFailed) return;

    if (_loaded) {
      // الربط ينتظر بناء [DomLikeListenable]؛ نُعيد المحاولة حتى ينجح بدل
      // الاعتماد على توقيت إطار واحد.
      if (!_scenePointerBound) _bindScenePointer();
      if (_autoRotate && !_isFlying && !_isCinematicTour) {
        _controls.autoRotate = true;
        _controls.autoRotateSpeed = 0.4;
      } else {
        // التدوير التلقائي يدور حول الهدف، فلا يجوز أن يعمل أثناء التحليق
        // إلى غرسة جديدة أو أثناء جولة الفردوس السينمائية.
        _controls.autoRotate = false;
      }
      // 2. حدود ناعمة لنقطة النظر قبل حساب الأوربت: تمنع السحب الطولي من
      //    رفع الكاميرا إلى السحب أو قذف النظر خارج حدود الجنة.
      if (!_isCinematicTour) {
        final t = _controls.target;
        if (widget.prototypeMode) {
          // Let OrbitControls translate camera and target together. Clamping
          // the target alone changes the viewing axis and displaces the island.
        } else {
          t.x = t.x.clamp(_kPanMinX, _kPanMaxX).toDouble();
          t.y = t.y.clamp(_kPanMinY, _kPanMaxY).toDouble();
          t.z = t.z.clamp(_kPanMinZ, _kPanMaxZ).toDouble();
        }
      }
      // OrbitControls.update() مطلوب دائمًا حتى أثناء الجولة السينمائية:
      // بدونه يتراكم الـstate الداخلي للتحكم ويسبب ارتجاجًا عند العودة.
      _controls.update();
      if (!_productionRenderFailed) {
        try {
          render();
        } catch (error, stackTrace) {
          _productionRenderFailed = true;
          final details = '$error\n$stackTrace';
          debugPrint('🔴 production render failed: $details');
          if (mounted && !_disposed) {
            setState(() => _productionInitError = details);
          }
        }
      }
    }

    Future.delayed(const Duration(milliseconds: 16), animate);
  }

  @override
  void dispose() {
    _disposed = true;
    _glbCache.clear();
    _periodTicker?.cancel();
    _decorTicker?.cancel();
    _clock.stop();
    _tourLabelNotifier.dispose();
    _pathShoulderMaterial?.dispose();
    _three3dRender.dispose();
    super.dispose();
  }
}

/// مقعد زينة نوع واحد: مرحلته العشوائية ووقت انتهائه.
class _DecorSlot {
  const _DecorSlot({required this.type, this.tier, this.stage, this.expiresAt});

  final RewardType type;
  final int? tier;
  final int? stage;
  final int? expiresAt;

  bool get planted => expiresAt != null;
}

/// لوحة «زينة الجنة»: صف لكل نوع، بمرتبته ومرحلته العشوائية ومؤقت تنازلي
/// حتى انتهاء الـ٢٤ ساعة. المؤقت هنا لا يعتمد على تحديث الشاشة الأم، بل
/// يعيد بناء نفسه كل ثانية.
class _DecorBoard extends StatefulWidget {
  const _DecorBoard({
    required this.slots,
    required this.onPlant,
    required this.onPlantAll,
  });

  final List<_DecorSlot> Function() slots;
  final void Function(RewardType type) onPlant;
  final VoidCallback onPlantAll;

  @override
  State<_DecorBoard> createState() => _DecorBoardState();
}

class _DecorBoardState extends State<_DecorBoard> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  String _countdown(int? expiresAt) {
    if (expiresAt == null) return '—';
    final left = expiresAt - DateTime.now().millisecondsSinceEpoch;
    if (left <= 0) return 'انتهت';
    final d = Duration(milliseconds: left);
    String two(int v) => NumberFormatter.toArabic(v).padLeft(2, '٠');
    return '${NumberFormatter.toArabic(d.inHours)}:'
        '${two(d.inMinutes % 60)}:'
        '${two(d.inSeconds % 60)}';
  }

  @override
  Widget build(BuildContext context) {
    final slots = widget.slots();
    final planted = slots.where((s) => s.planted).length;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        margin: const EdgeInsets.all(10),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(
          color: const Color(0xFF0D2818).withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(26),
          border: Border.all(
            color: const Color(0xFFFFD700).withValues(alpha: 0.35),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.timer_outlined,
                      color: Color(0xFFFFD700),
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'زينة الجنة',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFFFD700),
                            ),
                          ),
                          Text(
                            '٢٤ ساعة · عنصر واحد لكل نوع · '
                            '${NumberFormatter.toArabic(planted)} من '
                            '${NumberFormatter.toArabic(RewardType.values.length)}',
                            style: TextStyle(
                              fontSize: 10,
                              color: Colors.white.withValues(alpha: 0.65),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close, color: Colors.white54),
                      iconSize: 20,
                    ),
                  ],
                ),
                Divider(
                  color: const Color(0xFFFFD700).withValues(alpha: 0.15),
                  height: 18,
                ),
                for (final slot in slots)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Image.asset(
                          GardenAssets.getIconAsset(slot.type),
                          width: 24,
                          height: 24,
                          fit: BoxFit.contain,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                slot.type.displayName,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.white,
                                ),
                              ),
                              Text(
                                slot.planted
                                    ? 'المرتبة '
                                          '${NumberFormatter.toArabic(slot.tier ?? 0)}'
                                          ' · المرحلة '
                                          '${NumberFormatter.toArabic(slot.stage ?? 0)}'
                                    : 'غير مزروعة',
                                style: TextStyle(
                                  fontSize: 9,
                                  color: slot.planted
                                      ? const Color(0xFFFFD54F)
                                      : Colors.white38,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: const Color(
                                0xFFFFD700,
                              ).withValues(alpha: slot.planted ? 0.35 : 0.1),
                            ),
                          ),
                          child: Text(
                            _countdown(slot.expiresAt),
                            style: TextStyle(
                              fontSize: 11,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                              color: slot.planted
                                  ? const Color(0xFFFFD700)
                                  : Colors.white24,
                            ),
                          ),
                        ),
                        if (!slot.planted)
                          TextButton(
                            onPressed: () => widget.onPlant(slot.type),
                            style: TextButton.styleFrom(
                              foregroundColor: const Color(0xFFFFD700),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                              minimumSize: const Size(44, 32),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: const Text(
                              'اغرس',
                              style: TextStyle(fontSize: 11),
                            ),
                          )
                        else
                          const SizedBox(width: 44),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: planted == RewardType.values.length
                        ? null
                        : widget.onPlantAll,
                    icon: Icon(
                      Icons.auto_awesome,
                      size: 15,
                      color: planted == RewardType.values.length
                          ? Colors.white38
                          : const Color(0xFFFFD700),
                    ),
                    label: Text(
                      planted == RewardType.values.length
                          ? 'كل الأنواع مزروعة'
                          : 'أكمل الأنواع الناقصة',
                      style: TextStyle(
                        fontSize: 12,
                        color: planted == RewardType.values.length
                            ? Colors.white38
                            : const Color(0xFFFFD700),
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(
                        color: const Color(0xFFFFD700).withValues(
                          alpha: planted == RewardType.values.length
                              ? 0.15
                              : 0.45,
                        ),
                      ),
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
      ),
    );
  }
}
