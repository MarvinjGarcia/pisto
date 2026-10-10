import '../../core/api/api_client.dart';

class Statistics {
  Statistics(Map<String, dynamic> data)
    : timezone = data['timezone'] as String,
      from = data['from'] as String,
      to = data['to'] as String,
      totals = (data['totals'] as List).cast<Map<String, dynamic>>(),
      monthly = (data['monthly'] as List).cast<Map<String, dynamic>>(),
      categories = (data['categories'] as List).cast<Map<String, dynamic>>();
  final String timezone, from, to;
  final List<Map<String, dynamic>> totals, monthly, categories;
}

// Convert only the bounded visual ratio to double, never monetary totals.
double chartRatio(String amount, BigInt maximum) {
  if (maximum <= BigInt.zero) return 0;
  final scaled = BigInt.parse(amount) * BigInt.from(10000) ~/ maximum;
  if (scaled < BigInt.zero) return 0;
  if (scaled > BigInt.from(10000)) return 1;
  return scaled.toDouble() / 10000;
}

abstract interface class StatisticsRepository {
  Future<Statistics> statistics(String workspace, Map<String, String> filters);
}

class ApiStatisticsRepository implements StatisticsRepository {
  ApiStatisticsRepository(this.api);
  final ApiClient api;
  @override
  Future<Statistics> statistics(
    String workspace,
    Map<String, String> filters,
  ) async => Statistics(
    await api.get(
      '/workspaces/${Uri.encodeComponent(workspace)}/statistics?${Uri(queryParameters: filters).query}',
    ) as Map<String, dynamic>,
  );
}
