import 'dart:convert';
import 'dart:ui';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:web_socket_channel/status.dart' as status;
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:video_player/video_player.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:just_audio/just_audio.dart';

import 'anime_home.dart';
import 'change_password.dart';
import 'bug_sender.dart';
import 'nik_check.dart';
import 'admin_page.dart';
import 'home_page.dart';
import 'seller_page.dart';
import 'tools_gateway.dart';
import 'login_page.dart';

class DashboardPage extends StatefulWidget {
  final String username;
  final String password;
  final String role;
  final String expiredDate;
  final String sessionKey;
  final List<Map<String, dynamic>> listBug;
  final List<Map<String, dynamic>> listGroupBug;
  final List<Map<String, dynamic>> listPrivateBug;
  final List<Map<String, dynamic>> listChannelBug;
  final List<Map<String, dynamic>> listDoos;
  final List<dynamic> news;

  const DashboardPage({
    super.key,
    required this.username,
    required this.password,
    required this.role,
    required this.expiredDate,
    required this.listBug,
    this.listGroupBug = const [],
    this.listPrivateBug = const [],
    this.listChannelBug = const [],
    required this.listDoos,
    required this.sessionKey,
    required this.news,
  });

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage>
    with TickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;
  late WebSocketChannel channel;
  VideoPlayerController? _videoController;

  late String sessionKey;
  late String username;
  late String password;
  late String role;
  late String expiredDate;
  late List<Map<String, dynamic>> listBug;
  late List<Map<String, dynamic>> listGroupBug;
  late List<Map<String, dynamic>> listPrivateBug;
  late List<Map<String, dynamic>> listChannelBug;
  late List<Map<String, dynamic>> listDoos;
  late List<dynamic> newsList;
  String androidId = "unknown";

  int _bottomNavIndex = 0;
  Widget _selectedPage = const Placeholder();

  // ===== Stats =====
  int _onlineCount = 0;
  int _senderCount = 0;
  List<String> _onlineList = [];

  // ===== Update Info =====
  Map<String, dynamic>? _updateInfo;
  bool _showUpdateBanner = false;
  bool _updateBannerDismissed = false;

  // ===== Musik Relaksasi =====
  AudioPlayer? _audioPlayer;
  bool _musikPlaying = false;
  bool _musikLoading = false;
  String? _musikUrl;
  late AnimationController _waveController;
  late AnimationController _pulseController;
  late AnimationController _rotateController;

  // --- EXYZO LOGO COLOR PALETTE ---
  final Color solidBg      = const Color(0xFF0A0A12);   // Background gelap pekat
  final Color deepBg       = const Color(0xFF0D0D1A);   // Variasi background
  final Color neonGreen    = const Color(0xFF39FF6E);   // Hijau neon (logo kiri)
  final Color electricBlue = const Color(0xFF00C8FF);   // Biru elektrik (logo tengah)
  final Color vibrantPurple= const Color(0xFF8B5CF6);   // Ungu vibrant (logo kanan)
  final Color cardDark     = const Color(0xFF12121E);   // Card background
  final Color cardBorder   = const Color(0xFF1E1E30);   // Card border

  @override
  void initState() {
    super.initState();
    sessionKey  = widget.sessionKey;
    username    = widget.username;
    password    = widget.password;
    role        = widget.role;
    expiredDate = widget.expiredDate;
    listBug     = widget.listBug;
    listGroupBug  = widget.listGroupBug;
    listPrivateBug = widget.listPrivateBug;
    listChannelBug = widget.listChannelBug;
    listDoos    = widget.listDoos;
    newsList    = widget.news;

    _controller = AnimationController(
      duration: const Duration(milliseconds: 1000),
      vsync: this,
    );
    _animation = CurvedAnimation(parent: _controller, curve: Curves.easeInOut);
    _controller.forward();

    // Musik controllers
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    _rotateController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    );

    _audioPlayer = AudioPlayer();
    _audioPlayer!.playerStateStream.listen((state) {
      if (mounted) {
        setState(() {
          _musikPlaying = state.playing;
        });
        if (state.playing) {
          _waveController.repeat();
          _pulseController.repeat(reverse: true);
          _rotateController.repeat();
        } else {
          _waveController.stop();
          _pulseController.stop();
          _rotateController.stop();
        }
      }
    });

    _fetchMusikUrl();

    _initializeVideo();
    _selectedPage = _buildEnhancedDashboard();
    _initAndroidIdAndConnect();
    _fetchStats();
  }

  void _initializeVideo() {
    _videoController = VideoPlayerController.asset('assets/videos/banner.mp4')
      ..initialize().then((_) {
        if (mounted) {
          setState(() {});
          _videoController?.setLooping(true);
          _videoController?.play();
          _videoController?.setVolume(0);
        }
      }).catchError((e) {
        debugPrint("Video init error: $e");
      });
  }

  Future<void> _initAndroidIdAndConnect() async {
    final deviceInfo = await DeviceInfoPlugin().androidInfo;
    androidId = deviceInfo.id;
    _connectToWebSocket();
  }

  void _connectToWebSocket() {
    channel = WebSocketChannel.connect(Uri.parse('wss://ws:corexevolution.com:2001'));
    channel.sink.add(jsonEncode({
      "type": "validate",
      "key": sessionKey,
      "androidId": androidId,
    }));

    channel.stream.listen((event) {
      final data = jsonDecode(event);
      if (data['type'] == 'myInfo') {
        if (data['valid'] == false) {
          _handleInvalidSession("Session invalid, please re-login.");
        }
      }
      // ===== Terima update stats realtime =====
      if (data['type'] == 'statsUpdate') {
        if (mounted) {
          setState(() {
            _onlineCount = data['onlineUsers'] ?? _onlineCount;
            _senderCount = data['senderCount'] ?? _senderCount;
            _onlineList = List<String>.from(data['onlineList'] ?? _onlineList);
          });
        }
      }
      // ===== Terima info update APK =====
      if (data['type'] == 'updateAvailable') {
        if (mounted && !_updateBannerDismissed) {
          setState(() {
            _updateInfo = Map<String, dynamic>.from(data);
            _showUpdateBanner = true;
          });
        }
      }
    });
  }

  Future<void> _fetchMusikUrl() async {
    try {
      final res = await http
          .get(Uri.parse('http://corexevolution.com:2001/getMusik'))
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data['hasMusik'] == true && mounted) {
          setState(() => _musikUrl = data['musikUrl']);
        }
      }
    } catch (_) {}
  }

  Future<void> _toggleMusik() async {
    if (_musikUrl == null || _musikUrl!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text('Belum ada musik yang diset oleh owner.'),
        backgroundColor: cardDark,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ));
      return;
    }

    if (_musikPlaying) {
      await _audioPlayer?.pause();
    } else {
      setState(() => _musikLoading = true);
      try {
        await _audioPlayer?.setUrl(_musikUrl!);
        await _audioPlayer?.play();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Gagal memutar musik: $e'),
            backgroundColor: cardDark,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ));
        }
      } finally {
        if (mounted) setState(() => _musikLoading = false);
      }
    }
  }

  Future<void> _fetchStats() async {
    try {
      // Fetch sender count berdasarkan role
      final isMember = role.toLowerCase() == 'member';
      final endpoint = isMember
          ? 'http://corexevolution.com:2001/mySenderCount?key=$sessionKey'
          : 'http://corexevolution.com:2001/allSenderCount?key=$sessionKey';

      final res = await http.get(Uri.parse(endpoint));
      final data = jsonDecode(res.body);
      if (data['valid'] == true && mounted) {
        setState(() {
          _senderCount = data['count'] ?? 0;
        });
      }

      // Fetch online count & list
      final res2 = await http.get(
          Uri.parse('http://corexevolution.com:2001/onlineList?key=$sessionKey'));
      final data2 = jsonDecode(res2.body);
      if (data2['valid'] == true && mounted) {
        setState(() {
          _onlineCount = data2['onlineCount'] ?? 0;
          _onlineList = List<String>.from(data2['onlineList'] ?? []);
        });
      }
    } catch (_) {}
  }

  void _handleInvalidSession(String message) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: AlertDialog(
          backgroundColor: cardDark,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: electricBlue.withOpacity(0.5), width: 1),
          ),
          title: Row(
            children: [
              Icon(Icons.warning_rounded, color: neonGreen, size: 28),
              const SizedBox(width: 10),
              Text("Session Expired",
                  style: TextStyle(color: electricBlue, fontWeight: FontWeight.bold)),
            ],
          ),
          content: const Text("Session invalid, please re-login.",
              style: TextStyle(color: Colors.white70)),
          actions: [
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [neonGreen, electricBlue, vibrantPurple],
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: TextButton(
                onPressed: () {
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(builder: (_) => const LoginPage()),
                        (route) => false,
                  );
                },
                child: const Text("OK", style: TextStyle(color: Colors.white)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _onBottomNavTapped(int index) {
    setState(() {
      _bottomNavIndex = index;
      if (index == 0) {
        _selectedPage = _buildEnhancedDashboard();
      } else if (index == 1) {
        _selectedPage = HomePage(
          isGroup: false,
          username: username,
          password: password,
          sessionKey: sessionKey,
          listBug: listBug,
          listGroupBug: listGroupBug,
          listPrivateBug: listPrivateBug,
          listChannelBug: listChannelBug,
          role: role,
          expiredDate: expiredDate,
        );
      } else if (index == 2) {
        _selectedPage = HomeAnimePage();
      } else if (index == 3) {
        _selectedPage = ToolsPage(sessionKey: sessionKey, userRole: role, listDoos: listDoos);
      }
    });
  }

  void _navigateToAdminPage() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => AdminPage(sessionKey: sessionKey)));
  }

  void _navigateToSellerPage() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => SellerPage(keyToken: sessionKey)));
  }

  // ========== CUSTOMER SUPPORT POPUP ==========
  final TextEditingController _supportMsgController = TextEditingController();
  final List<Map<String, dynamic>> _supportMessages = [];
  bool _supportLoading = false;

  void _showSupportDialog() {
    // Auth dulu via WebSocket
    channel.sink.add(jsonEncode({"type": "auth", "key": sessionKey}));
    // Request pesan lama dengan owner
    channel.sink.add(jsonEncode({"type": "getMessages", "with": "owner"}));

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _buildSupportSheet(ctx),
    );
  }

  Widget _buildSupportSheet(BuildContext ctx) {
    return StatefulBuilder(
      builder: (ctx, setSheetState) {
        // Listen pesan baru dari WS
        channel.stream.listen((event) {
          try {
            final data = jsonDecode(event);
            if (data['type'] == 'messages' && data['with'] == 'owner') {
              setSheetState(() {
                _supportMessages.clear();
                _supportMessages.addAll(List<Map<String, dynamic>>.from(data['messages']));
              });
            } else if (data['type'] == 'chat') {
              final msg = Map<String, dynamic>.from(data['message']);
              if (msg['from'] == 'owner' || msg['to'] == 'owner') {
                setSheetState(() => _supportMessages.add(msg));
              }
            }
          } catch (_) {}
        });

        return DraggableScrollableSheet(
          initialChildSize: 0.85,
          maxChildSize: 0.95,
          minChildSize: 0.5,
          builder: (_, scrollCtrl) => Container(
            decoration: BoxDecoration(
              color: cardDark,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              border: Border.all(color: electricBlue.withOpacity(0.4)),
            ),
            child: Column(
              children: [
                // Handle bar
                Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 8),
                  width: 40, height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade700,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),

                // Header
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: [neonGreen.withOpacity(0.2), electricBlue.withOpacity(0.2)]),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.headset_mic_rounded, color: neonGreen, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ShaderMask(
                            shaderCallback: (b) => LinearGradient(colors: [neonGreen, electricBlue]).createShader(b),
                            child: const Text("Customer Support",
                                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                          ),
                          Text("Owner akan membalas via bot", style: TextStyle(color: Colors.grey.shade500, fontSize: 11)),
                        ],
                      ),
                      const Spacer(),
                      IconButton(
                        icon: Icon(Icons.close, color: Colors.grey.shade500),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ),

                Divider(color: electricBlue.withOpacity(0.2), height: 1),

                // Chat messages
                Expanded(
                  child: _supportMessages.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.chat_bubble_outline_rounded, color: Colors.grey.shade700, size: 48),
                              const SizedBox(height: 12),
                              Text("Belum ada pesan", style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
                              Text("Kirim pesan untuk memulai", style: TextStyle(color: Colors.grey.shade700, fontSize: 11)),
                            ],
                          ),
                        )
                      : ListView.builder(
                          controller: scrollCtrl,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          itemCount: _supportMessages.length,
                          itemBuilder: (_, i) {
                            final msg = _supportMessages[i];
                            final isMe = msg['fromMe'] == true || msg['from'] == username;
                            return Align(
                              alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                constraints: BoxConstraints(maxWidth: MediaQuery.of(ctx).size.width * 0.72),
                                decoration: BoxDecoration(
                                  gradient: isMe
                                      ? LinearGradient(colors: [neonGreen.withOpacity(0.3), electricBlue.withOpacity(0.3)])
                                      : null,
                                  color: isMe ? null : solidBg,
                                  borderRadius: BorderRadius.only(
                                    topLeft: const Radius.circular(16),
                                    topRight: const Radius.circular(16),
                                    bottomLeft: Radius.circular(isMe ? 16 : 4),
                                    bottomRight: Radius.circular(isMe ? 4 : 16),
                                  ),
                                  border: Border.all(
                                    color: isMe ? neonGreen.withOpacity(0.4) : cardBorder,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                                  children: [
                                    if (!isMe)
                                      Text("Owner", style: TextStyle(color: neonGreen, fontSize: 10, fontWeight: FontWeight.bold)),
                                    Text(msg['message'] ?? '', style: const TextStyle(color: Colors.white, fontSize: 13)),
                                    const SizedBox(height: 4),
                                    Text(
                                      msg['time'] != null ? _formatTime(msg['time']) : '',
                                      style: TextStyle(color: Colors.grey.shade600, fontSize: 10),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),

                // Input
                Container(
                  padding: EdgeInsets.only(
                    left: 16, right: 8, top: 12,
                    bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
                  ),
                  decoration: BoxDecoration(
                    color: solidBg,
                    border: Border(top: BorderSide(color: electricBlue.withOpacity(0.2))),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _supportMsgController,
                          style: const TextStyle(color: Colors.white, fontSize: 14),
                          maxLines: 3,
                          minLines: 1,
                          decoration: InputDecoration(
                            hintText: "Tulis pesan...",
                            hintStyle: TextStyle(color: Colors.grey.shade600),
                            filled: true,
                            fillColor: cardDark,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide.none,
                            ),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: [neonGreen, electricBlue]),
                          shape: BoxShape.circle,
                        ),
                        child: IconButton(
                          icon: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
                          onPressed: _supportLoading
                              ? null
                              : () {
                                  final msg = _supportMsgController.text.trim();
                                  if (msg.isEmpty) return;
                                  channel.sink.add(jsonEncode({
                                    "type": "support",
                                    "key": sessionKey,
                                    "message": msg,
                                  }));
                                  setSheetState(() {
                                    _supportMessages.add({
                                      "from": username,
                                      "to": "owner",
                                      "message": msg,
                                      "time": DateTime.now().toIso8601String(),
                                      "fromMe": true,
                                    });
                                  });
                                  _supportMsgController.clear();
                                },
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _formatTime(String iso) {
    try {
      final dt = DateTime.parse(iso).toLocal();
      return "${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}";
    } catch (_) {
      return "";
    }
  }
  // ========== END SUPPORT ==========

  void _showOnlineListDialog() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        decoration: BoxDecoration(
          color: cardDark,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(color: neonGreen.withOpacity(0.3)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 10, bottom: 8),
              width: 40, height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade700,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              child: Row(
                children: [
                  Icon(Icons.people_alt_rounded, color: neonGreen, size: 22),
                  const SizedBox(width: 12),
                  ShaderMask(
                    shaderCallback: (b) => LinearGradient(colors: [neonGreen, electricBlue]).createShader(b),
                    child: Text(
                      "Online Users ($_onlineCount)",
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: Icon(Icons.refresh, color: neonGreen),
                    onPressed: () { Navigator.pop(context); _fetchStats(); },
                  ),
                ],
              ),
            ),
            Divider(color: neonGreen.withOpacity(0.2), height: 1),
            _onlineList.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(30),
                    child: Column(
                      children: [
                        Icon(Icons.people_outline, color: Colors.grey.shade700, size: 48),
                        const SizedBox(height: 10),
                        Text("Tidak ada user online", style: TextStyle(color: Colors.grey.shade500)),
                      ],
                    ),
                  )
                : ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.4),
                    child: ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shrinkWrap: true,
                      itemCount: _onlineList.length,
                      itemBuilder: (_, i) {
                        final u = _onlineList[i];
                        final isMe = u == username;
                        return ListTile(
                          leading: Container(
                            width: 36, height: 36,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(colors: [neonGreen.withOpacity(0.3), electricBlue.withOpacity(0.3)]),
                            ),
                            child: Center(
                              child: Text(u[0].toUpperCase(),
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                            ),
                          ),
                          title: Text(
                            isMe ? "$u (You)" : u,
                            style: TextStyle(
                                color: isMe ? neonGreen : Colors.white,
                                fontWeight: isMe ? FontWeight.bold : FontWeight.normal),
                          ),
                          trailing: Container(
                            width: 8, height: 8,
                            decoration: BoxDecoration(
                              color: neonGreen,
                              shape: BoxShape.circle,
                              boxShadow: [BoxShadow(color: neonGreen.withOpacity(0.5), blurRadius: 4)],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildEnhancedDashboard() {
    return LayoutBuilder(
      builder: (context, constraints) => Container(
      height: constraints.maxHeight,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [solidBg, deepBg],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(top: 20, bottom: 100),
        child: Column(
          children: [
            // Stats Cards
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [cardDark, solidBg.withOpacity(0.8)],
                        ),
                        borderRadius: BorderRadius.circular(15),
                        border: Border.all(color: neonGreen.withOpacity(0.3)),
                        boxShadow: [
                          BoxShadow(color: neonGreen.withOpacity(0.08), blurRadius: 10),
                        ],
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.people_alt_rounded, color: neonGreen, size: 15),
                              const SizedBox(width: 5),
                              const Text("Online",
                                  style: TextStyle(color: Colors.white70, fontSize: 10)),
                            ],
                          ),
                          const SizedBox(height: 5),
                          GestureDetector(
                            onTap: _showOnlineListDialog,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text("$_onlineCount",
                                    style: const TextStyle(
                                        color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold)),
                                const SizedBox(width: 4),
                                Icon(Icons.arrow_forward_ios, color: neonGreen, size: 10),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 15),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [cardDark, solidBg.withOpacity(0.8)],
                        ),
                        borderRadius: BorderRadius.circular(15),
                        border: Border.all(color: electricBlue.withOpacity(0.3)),
                        boxShadow: [
                          BoxShadow(color: electricBlue.withOpacity(0.08), blurRadius: 10),
                        ],
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.hub_rounded, color: electricBlue, size: 15),
                              const SizedBox(width: 5),
                              Text(
                                role.toLowerCase() == 'member' ? "My Senders" : "Total Senders",
                                style: const TextStyle(color: Colors.white70, fontSize: 10),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text("$_senderCount",
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 15),

            // Banner Video
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 20),
              height: 200,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: electricBlue.withOpacity(0.4)),
                boxShadow: [
                  BoxShadow(color: electricBlue.withOpacity(0.15), blurRadius: 15, spreadRadius: 2),
                  BoxShadow(color: neonGreen.withOpacity(0.1), blurRadius: 20, spreadRadius: 1),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (_videoController != null && _videoController!.value.isInitialized)
                      FittedBox(
                        fit: BoxFit.cover,
                        child: SizedBox(
                          width: _videoController!.value.size.width,
                          height: _videoController!.value.size.height,
                          child: VideoPlayer(_videoController!),
                        ),
                      )
                    else
                      Container(
                        color: solidBg,
                        child: const Center(child: CircularProgressIndicator(color: Colors.white)),
                      ),
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Colors.transparent, solidBg.withOpacity(0.85)],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 20, left: 20, right: 20,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ShaderMask(
                            shaderCallback: (bounds) => LinearGradient(
                              colors: [neonGreen, electricBlue, vibrantPurple],
                            ).createShader(bounds),
                            child: const Text(
                              "Venxiper",
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 24,
                                fontFamily: 'Orbitron',
                              ),
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text("Upgrade to the New Venxiper",
                              style: TextStyle(color: electricBlue, fontSize: 14)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 25),

            // Join Exyzo Info Channel
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [cardDark, solidBg.withOpacity(0.8)],
                  ),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: electricBlue.withOpacity(0.4)),
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(15),
                    onTap: () async {
                      const url = 'https://t.me/MargaziOffc';
                      final uri = Uri.parse(url);
                      if (await canLaunchUrl(uri)) {
                        await launchUrl(uri, mode: LaunchMode.externalApplication);
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [neonGreen.withOpacity(0.2), electricBlue.withOpacity(0.2)],
                              ),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(FontAwesomeIcons.telegram, color: electricBlue, size: 20),
                          ),
                          const SizedBox(width: 15),
                          const Expanded(
                            child: Text("JOIN VENXIPER INFO CHANNEL",
                                style: TextStyle(
                                    color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)),
                          ),
                          Icon(Icons.arrow_forward_ios_rounded, color: electricBlue, size: 16),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 25),

            // ===== MUSIK RELAKSASI =====
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _buildMusikCard(),
            ),

            const SizedBox(height: 16),

            // Manage Bug Sender Button
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [neonGreen, electricBlue, vibrantPurple],
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                  ),
                  borderRadius: BorderRadius.circular(15),
                  boxShadow: [
                    BoxShadow(
                        color: electricBlue.withOpacity(0.4), blurRadius: 15, offset: const Offset(0, 4)),
                    BoxShadow(
                        color: neonGreen.withOpacity(0.2), blurRadius: 10, offset: const Offset(-2, 2)),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(15),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => BugSenderPage(
                            sessionKey: sessionKey,
                            username: username,
                            role: role,
                          ),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: const [
                          Icon(Icons.bug_report_rounded, color: Colors.white, size: 24),
                          SizedBox(width: 12),
                          Text(
                            "MANAGE BUG SENDER",
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 100),
          ],
        ),
      ),
    ));
  }

  // ===== MUSIK RELAKSASI CARD =====
  Widget _buildMusikCard() {
    final bool hasMusik = _musikUrl != null && _musikUrl!.isNotEmpty;

    return AnimatedBuilder(
      animation: Listenable.merge([_pulseController, _waveController, _rotateController]),
      builder: (context, child) {
        // Glow pulse saat playing
        final double glowSize = _musikPlaying
            ? 12 + (_pulseController.value * 10)
            : 8.0;

        return Container(
          width: double.infinity,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: _musikPlaying
                  ? neonGreen.withOpacity(0.6 + _pulseController.value * 0.4)
                  : electricBlue.withOpacity(0.3),
              width: _musikPlaying ? 1.5 : 1,
            ),
            gradient: LinearGradient(
              colors: _musikPlaying
                  ? [
                      const Color(0xFF0D1F14),
                      const Color(0xFF091A20),
                    ]
                  : [cardDark, solidBg.withOpacity(0.9)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: _musikPlaying
                    ? neonGreen.withOpacity(0.15 + _pulseController.value * 0.15)
                    : electricBlue.withOpacity(0.06),
                blurRadius: glowSize,
                spreadRadius: _musikPlaying ? 2 : 0,
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Header row ──────────────────────────────────
                Row(
                  children: [
                    // Disc animasi
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        // Outer glow ring
                        if (_musikPlaying)
                          Container(
                            width: 54,
                            height: 54,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: neonGreen.withOpacity(0.3 + _pulseController.value * 0.4),
                                width: 1.5,
                              ),
                            ),
                          ),
                        // Disc berputar
                        Transform.rotate(
                          angle: _musikPlaying
                              ? _rotateController.value * 2 * pi
                              : 0,
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: SweepGradient(
                                colors: [
                                  neonGreen.withOpacity(0.8),
                                  electricBlue.withOpacity(0.8),
                                  vibrantPurple.withOpacity(0.8),
                                  neonGreen.withOpacity(0.8),
                                ],
                              ),
                              boxShadow: _musikPlaying
                                  ? [BoxShadow(color: neonGreen.withOpacity(0.4), blurRadius: 10)]
                                  : [],
                            ),
                            child: Center(
                              child: Container(
                                width: 18,
                                height: 18,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: solidBg,
                                  border: Border.all(color: Colors.white24, width: 1),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(width: 14),

                    // Title & status
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ShaderMask(
                            shaderCallback: (b) => LinearGradient(
                              colors: _musikPlaying
                                  ? [neonGreen, electricBlue]
                                  : [Colors.white70, Colors.white54],
                            ).createShader(b),
                            child: const Text(
                              "MUSIK RELAKSASI",
                              style: TextStyle(
                                color: Colors.white,
                                fontFamily: 'Orbitron',
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                letterSpacing: 1.5,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: _musikPlaying
                                      ? neonGreen
                                      : hasMusik
                                          ? Colors.orange
                                          : Colors.grey.shade700,
                                  boxShadow: _musikPlaying
                                      ? [BoxShadow(color: neonGreen.withOpacity(0.8), blurRadius: 6)]
                                      : [],
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _musikPlaying
                                    ? "Sedang diputar..."
                                    : hasMusik
                                        ? "Siap diputar"
                                        : "Belum ada musik",
                                style: TextStyle(
                                  color: _musikPlaying
                                      ? neonGreen
                                      : Colors.grey.shade500,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // Play / Pause button
                    GestureDetector(
                      onTap: _musikLoading ? null : _toggleMusik,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: _musikPlaying
                                ? [neonGreen.withOpacity(0.9), electricBlue.withOpacity(0.9)]
                                : [
                                    electricBlue.withOpacity(0.3),
                                    vibrantPurple.withOpacity(0.3),
                                  ],
                          ),
                          boxShadow: _musikPlaying
                              ? [
                                  BoxShadow(
                                    color: neonGreen.withOpacity(0.4),
                                    blurRadius: 14,
                                    spreadRadius: 1,
                                  )
                                ]
                              : [],
                          border: Border.all(
                            color: _musikPlaying
                                ? neonGreen.withOpacity(0.6)
                                : electricBlue.withOpacity(0.3),
                          ),
                        ),
                        child: _musikLoading
                            ? Padding(
                                padding: const EdgeInsets.all(12),
                                child: CircularProgressIndicator(
                                  color: neonGreen,
                                  strokeWidth: 2,
                                ),
                              )
                            : Icon(
                                _musikPlaying
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: 26,
                              ),
                      ),
                    ),
                  ],
                ),

                // ── Wave visualizer (hanya saat playing) ────────
                if (_musikPlaying) ...[
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 28,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: List.generate(22, (i) {
                        // Setiap bar punya frekuensi animasi berbeda
                        final phase = (i / 22) * 2 * pi;
                        final wave = _waveController.value * 2 * pi;
                        final height = 6 + (sin(wave + phase) * 0.5 + 0.5) * 20;
                        final colors = [neonGreen, electricBlue, vibrantPurple];
                        final barColor = colors[i % 3];
                        return Container(
                          width: 3,
                          height: height,
                          margin: const EdgeInsets.symmetric(horizontal: 1.5),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(2),
                            color: barColor.withOpacity(0.7 + (height / 26) * 0.3),
                            boxShadow: [
                              BoxShadow(
                                color: barColor.withOpacity(0.4),
                                blurRadius: 4,
                              )
                            ],
                          ),
                        );
                      }),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCustomMenuIcon() {
    return Builder(
      builder: (context) => IconButton(
        icon: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
                width: 24, height: 2.5,
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(5))),
            const SizedBox(height: 5),
            Container(
                width: 16, height: 2.5,
                decoration: BoxDecoration(color: neonGreen, borderRadius: BorderRadius.circular(5))),
            const SizedBox(height: 5),
            Container(
                width: 8, height: 2.5,
                decoration: BoxDecoration(color: electricBlue, borderRadius: BorderRadius.circular(5))),
          ],
        ),
        onPressed: () => Scaffold.of(context).openDrawer(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: solidBg,
      drawer: _buildDrawer(),
      appBar: AppBar(
        backgroundColor: solidBg,
        elevation: 0,
        centerTitle: false,
        leading: _buildCustomMenuIcon(),
        title: ShaderMask(
          shaderCallback: (bounds) => LinearGradient(
            colors: [neonGreen, electricBlue],
          ).createShader(bounds),
          child: Text(
            "Hai, $username",
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
              fontSize: 20,
              letterSpacing: 0.5,
            ),
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.headset_mic_rounded, color: neonGreen, size: 26),
            onPressed: _showSupportDialog,
          ),
          IconButton(
            icon: Icon(Icons.account_circle_rounded, color: electricBlue, size: 28),
            onPressed: () {},
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Stack(
        children: [
          FadeTransition(opacity: _animation, child: _selectedPage),
          if (_showUpdateBanner && _updateInfo != null)
            _buildUpdateBanner(),
        ],
      ),
      extendBody: true,
      bottomNavigationBar: _buildFloatingBottomNav(),
    );
  }

  Widget _buildFloatingBottomNav() {
    return Container(
      margin: const EdgeInsets.only(left: 20, right: 20, bottom: 20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [cardDark.withOpacity(0.95), solidBg.withOpacity(0.95)],
        ),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: electricBlue.withOpacity(0.3)),
        boxShadow: [
          BoxShadow(color: electricBlue.withOpacity(0.2), blurRadius: 20, spreadRadius: 2, offset: const Offset(0, 5)),
          BoxShadow(color: neonGreen.withOpacity(0.1), blurRadius: 15, spreadRadius: 1),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(30),
        child: BottomNavigationBar(
          backgroundColor: Colors.transparent,
          type: BottomNavigationBarType.fixed,
          showSelectedLabels: false,
          showUnselectedLabels: false,
          selectedItemColor: neonGreen,
          unselectedItemColor: Colors.grey.shade600,
          currentIndex: _bottomNavIndex,
          onTap: _onBottomNavTapped,
          elevation: 0,
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.home_outlined), activeIcon: Icon(Icons.home), label: "Home"),
            BottomNavigationBarItem(
              icon: Icon(FontAwesomeIcons.whatsapp), activeIcon: Icon(FontAwesomeIcons.whatsapp), label: "WhatsApp"),
            BottomNavigationBarItem(
              icon: Icon(Icons.movie_filter_outlined), activeIcon: Icon(Icons.movie_filter), label: "Anime"),
            BottomNavigationBarItem(
              icon: Icon(Icons.build_outlined), activeIcon: Icon(Icons.build), label: "Tools"),
          ],
        ),
      ),
    );
  }

  void _showLogoutDialog() {
    showDialog(
      context: context,
      builder: (context) => BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: AlertDialog(
          backgroundColor: cardDark,
          shape: RoundedRectangleBorder(
            side: BorderSide(color: electricBlue.withOpacity(0.4)),
            borderRadius: BorderRadius.circular(15),
          ),
          title: Row(
            children: [
              const Icon(Icons.logout_rounded, color: Colors.redAccent, size: 28),
              const SizedBox(width: 10),
              const Text("Logout", style: TextStyle(color: Colors.white)),
            ],
          ),
          content: const Text("Are you sure you want to logout?",
              style: TextStyle(color: Colors.white70)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text("Cancel", style: TextStyle(color: Colors.grey[400])),
            ),
            Container(
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Colors.redAccent, Colors.red]),
                borderRadius: BorderRadius.circular(8),
              ),
              child: TextButton(
                onPressed: () async {
                  Navigator.pop(context);
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.clear();
                  if (!mounted) return;
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(builder: (_) => const LoginPage()),
                        (route) => false,
                  );
                },
                child: const Text("Logout", style: TextStyle(color: Colors.white)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDrawer() {
    return Drawer(
      backgroundColor: solidBg,
      child: Column(
        children: [
          // Banner Video
          Container(
            width: double.infinity,
            height: 200,
            decoration: BoxDecoration(
              border: Border(
                  bottom: BorderSide(
                      color: electricBlue.withOpacity(0.5), width: 2)),
              boxShadow: [
                BoxShadow(color: electricBlue.withOpacity(0.15), blurRadius: 10),
              ],
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (_videoController != null && _videoController!.value.isInitialized)
                  FittedBox(
                    fit: BoxFit.cover,
                    child: SizedBox(
                      width: _videoController!.value.size.width,
                      height: _videoController!.value.size.height,
                      child: VideoPlayer(_videoController!),
                    ),
                  )
                else
                  Container(
                    color: cardDark,
                    child: const Center(
                        child: CircularProgressIndicator(color: Colors.white)),
                  ),
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.transparent, solidBg.withOpacity(0.9)],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                ),
                Positioned(
                  bottom: 20, left: 20, right: 20,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ShaderMask(
                        shaderCallback: (bounds) => LinearGradient(
                          colors: [neonGreen, electricBlue, vibrantPurple],
                        ).createShader(bounds),
                        child: const Text(
                          "Venxiper",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'Orbitron',
                          ),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text("Powerful Bug Sender Tool",
                          style: TextStyle(color: electricBlue, fontSize: 14)),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Profile Info
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [solidBg, cardDark],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              border: Border(
                  bottom: BorderSide(color: electricBlue.withOpacity(0.3), width: 1)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Olaa, $username",
                  style: const TextStyle(
                      color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                        colors: [neonGreen, electricBlue, vibrantPurple]),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    role.toUpperCase(),
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1),
                  ),
                ),
              ],
            ),
          ),

          Expanded(
            child: Container(
              color: solidBg,
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 20),
                children: [
                  if (role.toLowerCase() == "owner") ...[
                    _buildDrawerItem(
                        Icons.admin_panel_settings_rounded, 'Admin Page', _navigateToAdminPage),
                    _buildDrawerItem(
                        Icons.storefront_rounded, 'Seller Page', _navigateToSellerPage),
                  ],
                  if (role.toLowerCase() == "reseller" || role.toLowerCase() == "vip")
                    _buildDrawerItem(
                        Icons.storefront_rounded, 'Seller Page', _navigateToSellerPage),
                  _buildDrawerItem(Icons.lock_clock_rounded, 'Change Password', () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => ChangePasswordPage(
                              username: username, sessionKey: sessionKey)),
                    );
                  }),
                  _buildDrawerItem(Icons.badge_rounded, 'NIK Check', () {
                    Navigator.pop(context);
                    Navigator.push(context,
                        MaterialPageRoute(builder: (_) => NikCheckerPage()));
                  }),

                  const SizedBox(height: 10),

                  // Logout Button
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(8),
                      border: Border(
                          left: BorderSide(color: Colors.redAccent.withOpacity(0.7), width: 3)),
                    ),
                    child: ListTile(
                      leading: const Icon(Icons.logout_rounded, color: Colors.redAccent),
                      title: const Text('Logout',
                          style: TextStyle(
                              color: Colors.redAccent, fontWeight: FontWeight.w600)),
                      trailing: Icon(Icons.arrow_forward_ios_rounded,
                          color: Colors.redAccent.withOpacity(0.7), size: 14),
                      onTap: () {
                        Navigator.pop(context);
                        _showLogoutDialog();
                      },
                    ),
                  ),

                  const SizedBox(height: 15),

                  // Credits
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      children: [
                        ShaderMask(
                          shaderCallback: (bounds) => LinearGradient(
                            colors: [neonGreen, electricBlue],
                          ).createShader(bounds),
                          child: const Text(
                            "Credits",
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text("@LittleEkz [ Developer ]",
                            style: TextStyle(color: Colors.grey.shade600, fontSize: 10)),
                        const SizedBox(height: 3),
                        Text("@MargaziOffc [ CHANNEL ]",
                            style: TextStyle(color: Colors.grey.shade600, fontSize: 10)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDrawerItem(IconData icon, String title, VoidCallback onTap) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [cardDark, solidBg.withOpacity(0.5)],
        ),
        borderRadius: BorderRadius.circular(8),
        border: Border(left: BorderSide(color: electricBlue, width: 3)),
      ),
      child: ListTile(
        leading: Icon(icon, color: neonGreen),
        title: Text(title,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500)),
        trailing:
            Icon(Icons.arrow_forward_ios_rounded, color: Colors.grey.shade600, size: 14),
        onTap: onTap,
      ),
    );
  }

  // ===== UPDATE FLOATING BANNER =====
  Widget _buildUpdateBanner() {
    final version = _updateInfo?['version'] ?? '?';
    return Positioned(
      top: 10,
      left: 16,
      right: 16,
      child: Material(
        color: Colors.transparent,
        elevation: 8,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [vibrantPurple.withOpacity(0.95), electricBlue.withOpacity(0.95)],
            ),
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(color: vibrantPurple.withOpacity(0.5), blurRadius: 16, spreadRadius: 1),
            ],
          ),
          child: Row(
            children: [
              const Icon(Icons.system_update_rounded, color: Colors.white, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: GestureDetector(
                  onTap: _showUpdateDetailDialog,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        "Update Tersedia!",
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      Text(
                        "Versi $version  •  Tap untuk detail",
                        style: const TextStyle(color: Colors.white70, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, color: Colors.white70, size: 18),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () {
                  setState(() {
                    _showUpdateBanner = false;
                    _updateBannerDismissed = true;
                  });
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showUpdateDetailDialog() {
    final version = _updateInfo?['version'] ?? '-';
    final description = _updateInfo?['description'] ?? '-';
    final downloadUrl = 'http://corexevolution.com:2001/downloadUpdate?key=$sessionKey';

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: cardDark,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(color: vibrantPurple.withOpacity(0.5)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle bar
            Center(
              child: Container(
                width: 40, height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: Colors.grey.shade700,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [vibrantPurple.withOpacity(0.3), electricBlue.withOpacity(0.3)]),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.system_update_rounded, color: vibrantPurple, size: 24),
                ),
                const SizedBox(width: 14),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ShaderMask(
                      shaderCallback: (b) => LinearGradient(colors: [vibrantPurple, electricBlue]).createShader(b),
                      child: const Text("Update Tersedia",
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
                    ),
                    Text("Versi $version",
                        style: TextStyle(color: electricBlue, fontSize: 13, fontWeight: FontWeight.w600)),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 20),
            Divider(color: vibrantPurple.withOpacity(0.2), height: 1),
            const SizedBox(height: 16),
            Text("📝 Catatan Update:",
                style: TextStyle(color: Colors.grey.shade400, fontSize: 12, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: solidBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: vibrantPurple.withOpacity(0.2)),
              ),
              child: Text(description,
                  style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.5)),
            ),
            const SizedBox(height: 8),
            Text(
              "ℹ️ Jika kamu sudah menggunakan versi terbaru, abaikan notifikasi ini.",
              style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: Colors.grey.shade700),
                      ),
                    ),
                    child: const Text("Tutup", style: TextStyle(color: Colors.white54)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [vibrantPurple, electricBlue]),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: TextButton(
                      onPressed: () async {
                        Navigator.pop(context);
                        final uri = Uri.parse(downloadUrl);
                        if (await canLaunchUrl(uri)) {
                          await launchUrl(uri, mode: LaunchMode.externalApplication);
                        }
                      },
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: const Text("Download APK",
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    channel.sink.close(status.goingAway);
    _controller.dispose();
    _waveController.dispose();
    _pulseController.dispose();
    _rotateController.dispose();
    _audioPlayer?.dispose();
    _videoController?.dispose();
    super.dispose();
  }
}

class NewsMedia extends StatelessWidget {
  final String url;
  const NewsMedia({super.key, required this.url});

  @override
  Widget build(BuildContext context) {
    return Image.network(
      url,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) => Container(
        color: const Color(0xFF0A0A12),
        child: const Center(child: Icon(Icons.broken_image, color: Colors.grey)),
      ),
    );
  }
}