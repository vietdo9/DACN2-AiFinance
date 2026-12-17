import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:intl/intl.dart';
import 'package:fl_chart/fl_chart.dart';
import '../services/api_service.dart';
import '../widgets/finwise_brand_mark.dart';
import '../services/notification_sync_service.dart';
import '../models/transaction_model.dart';
import 'add_transaction_screen.dart';

class DashboardScreen extends StatefulWidget {
  final Function(int) onNavigateTab;
  const DashboardScreen({super.key, required this.onNavigateTab});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> with WidgetsBindingObserver {
  final currencyFormat = NumberFormat.currency(locale: 'vi_VN', symbol: 'đ');
  bool _isLoading = true;
  Map<String, dynamic> _summary = {};
  List<TransactionModel> _recentTransactions = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadData(showLoading: true);
    NotificationSyncService().checkPermission();
    NotificationSyncService().dataRefreshTrigger.addListener(_onAutoRefresh);
    NotificationSyncService().lastCapturedMessage.addListener(_onAutoRefresh);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    NotificationSyncService().dataRefreshTrigger.removeListener(_onAutoRefresh);
    NotificationSyncService().lastCapturedMessage.removeListener(_onAutoRefresh);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadData(showLoading: false);
    }
  }

  void _onAutoRefresh() {
    if (mounted) {
      _loadData(showLoading: false);
    }
  }

  Future<void> _loadData({bool showLoading = false}) async {
    if (showLoading && _summary.isEmpty) {
      setState(() => _isLoading = true);
    }
    final results = await Future.wait([
      ApiService().getSummary(),
      ApiService().getTransactions(),
    ]);
    if (mounted) {
      setState(() {
        final summaryData = results[0] as Map<String, dynamic>;
        if (summaryData.isNotEmpty) {
          _summary = summaryData;
        }
        final txs = results[1] as List<TransactionModel>;
        txs.sort((a, b) => a.compareToTime(b));
        _recentTransactions = txs.take(5).toList();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    double totalBalance = (_summary['total_balance'] as num?)?.toDouble() ?? 0.0;
    final income = (_summary['this_month_income'] as num?)?.toDouble() ?? 0.0;
    final expense = (_summary['this_month_expense'] as num?)?.toDouble() ?? 0.0;
    final categoryBreakdown = (_summary['expense_by_category'] as List?) ?? [];

    // Tự động tính số dư ròng (Net Balance) nếu API chưa kịp cập nhật số dư
    if (totalBalance == 0.0 && (income > 0 || expense > 0)) {
      totalBalance = income - expense;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (kIsWeb && constraints.maxWidth >= 900) {
          return _buildWideWebDashboard(
            totalBalance: totalBalance,
            income: income,
            expense: expense,
            categoryBreakdown: categoryBreakdown,
          );
        }
        return _buildMobileDashboard(totalBalance, income, expense, categoryBreakdown);
      },
    );
  }

  Widget _buildMobileDashboard(double totalBalance, double income, double expense, List<dynamic> categoryBreakdown) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF4F46E5).withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: kIsWeb
                  ? const FinWiseBrandMark(size: 24, fallbackIcon: Icons.account_balance_wallet_outlined, fallbackIconSize: 20)
                  : const Icon(Icons.account_balance_wallet_outlined, color: Color(0xFF4F46E5), size: 20),
            ),
            const SizedBox(width: 10),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('FinWise AI', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 18, color: Color(0xFF1E293B))),
                Text('Sổ thu chi cá nhân', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.sync, color: Color(0xFF4F46E5)),
            tooltip: 'Đồng bộ ngay',
            onPressed: () => _loadData(showLoading: false),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _loadData(showLoading: false),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Current balance and monthly totals
              _buildBalanceCard(totalBalance, income, expense),

              const SizedBox(height: 16),

              // Banner Trạng Thái Bắt Thông Báo Tự Động (ShopeePay, MoMo, Bank)
              _buildNotificationListenerBanner(),

              const SizedBox(height: 16),

              // 2. Banner Trí Tuệ Nhân Tạo (AI Smart Insight)
              _buildAiInsightBanner(),

              const SizedBox(height: 20),

              // 3. Phân bổ chi tiêu theo Danh mục (Pie Chart)
              if (categoryBreakdown.isNotEmpty) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text('Chi tiêu theo danh mục', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1E293B))),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEEF2FF),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFFC7D2FE)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.calendar_today_outlined, size: 12, color: Color(0xFF4F46E5)),
                          const SizedBox(width: 4),
                          Text(expense > 0 ? 'Tháng này' : 'Toàn bộ', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: Color(0xFF4F46E5))),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _buildCategoryChart(categoryBreakdown),
                const SizedBox(height: 24),
              ],

              // 4. Lịch sử giao dịch gần đây
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(child: Text('Giao dịch gần đây', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1E293B)))),
                  TextButton(
                    onPressed: () => widget.onNavigateTab(1),
                    child: const Text('Xem tất cả', style: TextStyle(color: Color(0xFF4F46E5))),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _buildRecentTransactionsList(),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: const Color(0xFF4F46E5),
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('Thêm Thu/Chi', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        onPressed: () async {
          final result = await Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const AddTransactionScreen()),
          );
          if (result == true) {
            NotificationSyncService().dataRefreshTrigger.value++;
            _loadData(showLoading: false);
          }
        },
      ),
    );
  }

  Widget _buildWideWebDashboard({
    required double totalBalance,
    required double income,
    required double expense,
    required List<dynamic> categoryBreakdown,
  }) {
    final periodLabel = expense > 0 ? 'Tháng này' : 'Toàn bộ';

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleSpacing: 32,
        title: const Row(
          children: [
            FinWiseBrandMark(size: 26, fallbackIcon: Icons.account_balance_wallet_outlined, fallbackIconSize: 22),
            SizedBox(width: 10),
            Text('FinWise AI', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 18, color: Color(0xFF1E293B))),
            SizedBox(width: 12),
            Text('Sổ thu chi cá nhân', style: TextStyle(fontSize: 13, color: Color(0xFF64748B))),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.sync, color: Color(0xFF4F46E5)),
            tooltip: 'Đồng bộ ngay',
            onPressed: () => _loadData(showLoading: false),
          ),
          const SizedBox(width: 20),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _loadData(showLoading: false),
        child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(32, 28, 32, 40),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1440),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(flex: 2, child: _buildWideStatCard('Số dư hiện tại', totalBalance, prominent: true)),
                        const SizedBox(width: 16),
                        Expanded(child: _buildWideStatCard('Thu tháng này', income, valueColor: const Color(0xFF15803D))),
                        const SizedBox(width: 16),
                        Expanded(child: _buildWideStatCard('Chi tháng này', expense, valueColor: const Color(0xFFB91C1C))),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Expanded(child: _buildWideNotificationCard()),
                        const SizedBox(width: 16),
                        Expanded(child: _buildWideForecastCard()),
                      ],
                    ),
                    const SizedBox(height: 28),
                    if (categoryBreakdown.isNotEmpty)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 6,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _buildWideSectionHeading('Chi tiêu theo danh mục', periodLabel),
                                const SizedBox(height: 12),
                                _buildCategoryChart(categoryBreakdown),
                              ],
                            ),
                          ),
                          const SizedBox(width: 24),
                          Expanded(
                            flex: 5,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _buildWideSectionHeading('Giao dịch gần đây', 'Xem tất cả', onAction: () => widget.onNavigateTab(1)),
                                const SizedBox(height: 12),
                                _buildRecentTransactionsList(),
                              ],
                            ),
                          ),
                        ],
                      )
                    else ...[
                      _buildWideSectionHeading('Giao dịch gần đây', 'Xem tất cả', onAction: () => widget.onNavigateTab(1)),
                      const SizedBox(height: 12),
                      _buildRecentTransactionsList(),
                    ],
                  ],
                ),
              ),
            ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: const Color(0xFF4F46E5),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Thêm thu/chi', style: TextStyle(fontWeight: FontWeight.w600)),
        onPressed: () async {
          final result = await Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const AddTransactionScreen()),
          );
          if (result == true) {
            NotificationSyncService().dataRefreshTrigger.value++;
            _loadData(showLoading: false);
          }
        },
      ),
    );
  }

  Widget _buildWideStatCard(String label, double value, {Color valueColor = const Color(0xFF1E293B), bool prominent = false}) {
    return SizedBox(
      height: 136,
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(label, style: const TextStyle(fontSize: 14, color: Color(0xFF64748B))),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  currencyFormat.format(value),
                  style: TextStyle(fontSize: prominent ? 30 : 22, height: 1.2, fontWeight: FontWeight.w600, color: valueColor),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
  Widget _buildWideSectionHeading(String title, String trailing, {VoidCallback? onAction}) {
    return Row(
      children: [
        Expanded(
          child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Color(0xFF1E293B))),
        ),
        const SizedBox(width: 12),
        if (onAction != null)
          TextButton(onPressed: onAction, child: Text(trailing, style: const TextStyle(color: Color(0xFF4F46E5))))
        else
          Text(trailing, style: const TextStyle(fontSize: 13, color: Color(0xFF64748B))),
      ],
    );
  }
  Widget _buildWideNotificationCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: const Row(
        children: [
          Icon(Icons.notifications_none, color: Color(0xFF64748B), size: 20),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('Tự động ghi nhận giao dịch', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: Color(0xFF1E293B))),
                SizedBox(height: 4),
                Text('Thông báo ngân hàng được nhận trên ứng dụng Android', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
              ],
            ),
          ),
        ],
      ),
    );
  }
  Widget _buildWideForecastCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          const Icon(Icons.show_chart, color: Color(0xFF64748B), size: 20),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('Dự báo tài chính', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: Color(0xFF1E293B))),
                SizedBox(height: 4),
                Text('Xu hướng chi tiêu trong 7 ngày tới', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
              ],
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton.icon(
            onPressed: () => widget.onNavigateTab(2),
            icon: const Icon(Icons.arrow_forward, size: 16),
            label: const Text('Mở dự báo'),
          ),
        ],
      ),
    );
  }

  Widget _buildBalanceCard(double balance, double income, double expense) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Số dư hiện tại', style: TextStyle(color: Color(0xFF64748B), fontSize: 13)),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                currencyFormat.format(balance),
                style: const TextStyle(color: Color(0xFF1E293B), fontSize: 32, height: 1.15, fontWeight: FontWeight.w600),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(child: _buildMonthlyTotal('Thu tháng này', income, const Color(0xFF15803D), Icons.south_west)),
              const SizedBox(width: 12),
              Expanded(child: _buildMonthlyTotal('Chi tháng này', expense, const Color(0xFFB91C1C), Icons.north_east)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMonthlyTotal(String label, double value, Color color, IconData icon) {
    return Container(
      constraints: const BoxConstraints(minHeight: 72),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 14),
              const SizedBox(width: 6),
              Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)))),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(currencyFormat.format(value), style: TextStyle(fontSize: 15, height: 1.1, fontWeight: FontWeight.w600, color: color)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAiInsightBanner() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.show_chart, color: Color(0xFF4F46E5), size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Text('Dự báo chi tiêu', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Color(0xFF1E293B))),
                    SizedBox(height: 4),
                    Text('Xem xu hướng chi tiêu trong 7 ngày tới', style: TextStyle(fontSize: 12, height: 1.35, color: Color(0xFF64748B))),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              onPressed: () => widget.onNavigateTab(2),
              icon: const Icon(Icons.arrow_forward, size: 16),
              label: const Text('Mở dự báo'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(48, 44),
                foregroundColor: const Color(0xFF3730A3),
                side: const BorderSide(color: Color(0xFFCBD5E1)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _resolveCategoryColor(dynamic cat, int fallbackIndex) {
    if (cat is Map) {
      // 1. Lấy từ category_code để đảm bảo đồng nhất tuyệt đối với màu khi nhập/quản lý giao dịch
      final code = cat['category_code']?.toString();
      switch (code) {
        case 'AN_UONG':
          return const Color(0xFFF59E0B); // Cam
        case 'DI_LAI':
          return const Color(0xFF3B82F6); // Xanh dương
        case 'MUA_SAM':
          return const Color(0xFFEC4899); // Hồng cánh sen
        case 'HOA_DON':
          return const Color(0xFF8B5CF6); // Tím
        case 'NHA_O':
          return const Color(0xFF10B981); // Xanh lá
        case 'GIAI_TRI':
          return const Color(0xFF6366F1); // Indigo
        case 'SUC_KHOE':
          return const Color(0xFFEF4444); // Đỏ
        case 'HOC_TAP':
          return const Color(0xFF14B8A6); // Ngọc lam
        case 'TIET_KIEM_DAU_TU':
          return const Color(0xFF06B6D4); // Cyan
        case 'THU_NHAP':
          return const Color(0xFF22C55E); // Xanh lá sáng
        case 'TIEN_CHUYEN_DEN':
          return const Color(0xFF10B981);
        case 'THU_KHAC':
          return const Color(0xFF14B8A6);
      }

      // 2. Nếu không có mã khớp, lấy mã màu hex từ server trả về
      final hex = cat['color']?.toString();
      if (hex != null && hex.isNotEmpty) {
        try {
          final clean = hex.replaceFirst('#', '');
          if (clean.length == 6) {
            return Color(int.parse('FF$clean', radix: 16));
          }
        } catch (_) {}
      }
    }

    // 3. Fallback danh sách màu hài hòa
    final fallbackColors = [
      const Color(0xFFF59E0B),
      const Color(0xFFEC4899),
      const Color(0xFF3B82F6),
      const Color(0xFF8B5CF6),
      const Color(0xFF10B981),
      const Color(0xFF6366F1),
      const Color(0xFFEF4444),
    ];
    return fallbackColors[fallbackIndex % fallbackColors.length];
  }

  Widget _buildCategoryChart(List<dynamic> categories) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 440;
          final legend = List.generate(categories.length, (i) {
            final cat = categories[i];
            final color = _resolveCategoryColor(cat, i);
            final name = cat['category_name']?.toString() ?? 'Khác';
            final amount = currencyFormat.format(cat['total']);
            return Row(
              children: [
                Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Color(0xFF475569))),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: isNarrow ? constraints.maxWidth * 0.48 : null,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(amount, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Color(0xFF334155))),
                  ),
                ),
              ],
            );
          });

          return Column(
            children: [
              SizedBox(
                height: isNarrow ? 168 : 180,
                child: PieChart(
                  PieChartData(
                    sectionsSpace: 3,
                    centerSpaceRadius: isNarrow ? 36 : 40,
                    sections: List.generate(categories.length, (i) {
                      final cat = categories[i];
                      final pct = (cat['percentage'] as num?)?.toDouble() ?? 10.0;
                      return PieChartSectionData(
                        color: _resolveCategoryColor(cat, i),
                        value: pct,
                        title: '${pct.toStringAsFixed(0)}%',
                        radius: isNarrow ? 42 : 45,
                        titleStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.white),
                      );
                    }),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (isNarrow)
                Column(
                  children: [for (var i = 0; i < legend.length; i++) ...[if (i > 0) const SizedBox(height: 8), legend[i]]],
                )
              else
                Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  children: List.generate(categories.length, (i) {
                    final cat = categories[i];
                    final color = _resolveCategoryColor(cat, i);
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(width: 9, height: 9, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                        const SizedBox(width: 6),
                        Text('${cat['category_name']}: ${currencyFormat.format(cat['total'])}', style: const TextStyle(fontSize: 12, color: Color(0xFF475569))),
                      ],
                    );
                  }),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildRecentTransactionsList() {
    if (_recentTransactions.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFF1F5F9)),
        ),
        child: Column(
          children: [
            const Icon(Icons.receipt_long_outlined, size: 36, color: Color(0xFF94A3B8)),
            const SizedBox(height: 8),
            const Text(
              'Chưa có giao dịch nào',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF334155)),
            ),
            const SizedBox(height: 4),
            const Text(
              'Hãy bấm nút "Thêm Thu/Chi" góc dưới để ghi lại khoản tiền đầu tiên của bạn!',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
            ),
          ],
        ),
      );
    }

    return Column(
      children: _recentTransactions.map((tx) {
        final isIncome = tx.type == 'income';
        final color = isIncome ? const Color(0xFF10B981) : const Color(0xFFEF4444);
        final dateStr = DateFormat('dd/MM/yyyy').format(tx.transactionDate);
        final timeSuffix = tx.createdAt != null
            ? ' • ${DateFormat('HH:mm').format(tx.createdAt!.toLocal())}'
            : '';

        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 6, offset: const Offset(0, 2)),
            ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  isIncome ? Icons.arrow_downward : Icons.arrow_upward,
                  color: color,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tx.note.isNotEmpty ? tx.note : (tx.categoryName ?? tx.categoryCode),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF1E293B)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Expanded(
                          child: Text('$dateStr$timeSuffix', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
                        ),
                        if (tx.aiPredicted) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: const Color(0xFF4F46E5).withOpacity(0.12),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text('AI PhoBERT', style: TextStyle(color: Color(0xFF4F46E5), fontSize: 9, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 112,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    '${isIncome ? '+' : '-'}${currencyFormat.format(tx.amount)}',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: color),
                  ),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  /// Banner hiển thị trạng thái lắng nghe thông báo biến động số dư
  Widget _buildNotificationListenerBanner() {
    return ValueListenableBuilder<bool>(
      valueListenable: NotificationSyncService().isPermissionEnabled,
      builder: (context, isEnabled, child) {
        if (!isEnabled) {
          final canRequestPermission = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
          return Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.notifications_none, color: Color(0xFF64748B), size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Tự động ghi nhận giao dịch', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Color(0xFF334155))),
                          const SizedBox(height: 4),
                          Text(
                            canRequestPermission
                                ? 'Cho phép FinWise đọc thông báo ngân hàng trên thiết bị này'
                                : 'Tính năng này cần quyền thông báo trên ứng dụng Android',
                            style: const TextStyle(fontSize: 12, height: 1.35, color: Color(0xFF64748B)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (canRequestPermission) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () async => NotificationSyncService().requestPermission(),
                      icon: const Icon(Icons.notifications_active_outlined, size: 18),
                      label: const Text('Cấp quyền'),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 44),
                        foregroundColor: const Color(0xFF3730A3),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          );
        }

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: Color(0xFF15803D),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Tự động ghi nhận giao dịch đang bật',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Color(0xFF334155)),
                ),
              ),
              const Icon(Icons.check_circle_outline, size: 18, color: Color(0xFF15803D)),
            ],
          ),
        );
      },
    );
  }
}

