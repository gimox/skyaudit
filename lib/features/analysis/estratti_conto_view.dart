import 'package:universal_io/io.dart';
import 'package:intl/intl.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:excel/excel.dart' hide Border;
import 'package:file_picker/file_picker.dart';
import 'package:travel_check/features/upload/providers/estratto_conto_provider.dart';
import 'package:travel_check/features/upload/models/estratto_conto.dart';
import 'package:travel_check/features/upload/models/tracciato_sap.dart';
import 'package:travel_check/features/upload/providers/tracciato_sap_provider.dart';
import 'package:travel_check/features/upload/models/estratto_amex.dart';
import 'package:travel_check/features/upload/providers/estratto_amex_provider.dart';
import 'package:travel_check/features/upload/models/tracciato_contabile.dart';
import 'package:travel_check/features/upload/providers/tracciato_contabile_provider.dart';
import 'package:travel_check/features/upload/providers/anagrafica_provider.dart';
import 'package:travel_check/core/theme/app_theme.dart';
import 'package:travel_check/features/upload/providers/log_history_provider.dart';
import 'package:travel_check/features/upload/models/log_history.dart';
import 'package:travel_check/features/upload/models/trasferte_sap.dart';
import 'package:travel_check/features/upload/providers/trasferte_sap_provider.dart';
import 'package:travel_check/features/settings/providers/dictionary_provider.dart';
import 'package:travel_check/shared/widgets/file_selection_dialog.dart';

// Filter providers for Estratti Conto
final ecSelectedTrasfertaProvider = StateProvider<String?>((ref) => null);
final ecSelectedImportoProvider = StateProvider<String?>((ref) => null);
final ecSelectedSocietaProvider = StateProvider<String?>((ref) => null);
final ecStartDateProvider = StateProvider<DateTime?>((ref) => null);
final ecEndDateProvider = StateProvider<DateTime?>((ref) => null);
final ecSelectedTipiServizioProvider = StateProvider<Set<String>>((ref) => {});
final ecSelectedTipiDipendenteProvider = StateProvider<Set<String>>((ref) => {});
final ecSelectedLogHistoryIdsProvider = StateProvider<Set<String>>((ref) => {});
final ecFilterOspitiProvider = StateProvider<bool>((ref) => false);
final ecFilterTopProvider = StateProvider<bool>((ref) => false);
final ecSortAscendingProvider = StateProvider<bool>((ref) => false);
final ecPageProvider = StateProvider<int>((ref) => 0);
final ecExpandAllProvider = StateProvider<bool>((ref) => true);

enum EcIncrocioSapFilter { all, matched, notMatched }
final ecIncrocioSapFilterProvider = StateProvider<EcIncrocioSapFilter>((ref) => EcIncrocioSapFilter.all);

enum EcSapMatchFilter { all, match, diff, missing }
final ecSapMatchFilterProvider = StateProvider<EcSapMatchFilter>((ref) => EcSapMatchFilter.all);

class EstrattiContoView extends ConsumerStatefulWidget {
  const EstrattiContoView({super.key});

  @override
  ConsumerState<EstrattiContoView> createState() => _EstrattiContoViewState();
}

class _EstrattiContoViewState extends ConsumerState<EstrattiContoView> {
  final _trasfertaController = TextEditingController();
  final _importoController = TextEditingController();
  final _scrollController = ScrollController();
  final _statsScrollController = ScrollController();
  bool _isOspitiInfoExpanded = false;
  bool _isTopInfoExpanded = false;

  @override
  void initState() {
    super.initState();
    _trasfertaController.text = ref.read(ecSelectedTrasfertaProvider) ?? '';
    _importoController.text = ref.read(ecSelectedImportoProvider) ?? '';
  }

  @override
  void dispose() {
    _trasfertaController.dispose();
    _importoController.dispose();
    _scrollController.dispose();
    _statsScrollController.dispose();
    super.dispose();
  }

  static String _cleanT(String? s) {
    if (s == null) return '';
    return s.trim().split('.')[0].replaceAll(RegExp(r'^0+'), '');
  }

  static bool _isValidTrasferta(String? s) {
    if (s == null) return false;
    final trimmed = s.trim();
    if (trimmed.isEmpty) return false;
    final clean = _cleanT(trimmed);
    if (clean.isEmpty) return false;
    final upper = trimmed.toUpperCase();
    if (upper == 'SENZA TRASFERTA' ||
        upper == 'NA' ||
        upper == 'N/A' ||
        upper == 'ID TRASFERTA' ||
        upper == 'NULL') {
      return false;
    }
    return true;
  }

  static String _formatCidWithName(String cid, Map<String, String> anagraficaMap) {
    final cleanCid = cid.trim();
    if (cleanCid.isEmpty) return '-';
    final name = anagraficaMap[cleanCid] ??
        anagraficaMap[cleanCid.padLeft(8, '0')] ??
        anagraficaMap[cleanCid.replaceFirst(RegExp(r'^0+'), '')];
    if (name != null && name.trim().isNotEmpty) {
      return '$cleanCid - ${name.trim()}';
    }
    return cleanCid;
  }

  @override
  Widget build(BuildContext context) {
    final allRecords = ref.watch(estrattoContoProvider);
    final allPositiveCount = allRecords.where((r) => r.totaleServizio > 0.001).length;
    final allSapRecords = ref.watch(tracciatoSapProvider);
    final allTrasferteSap = ref.watch(trasferteSapProvider);
    final allAmexRecords = ref.watch(estrattoAmexProvider);
    final allContabileRecords = ref.watch(tracciatoContabilesProvider);
    final allLogs = ref.watch(logHistoryProvider);
    final filterOspiti = ref.watch(ecFilterOspitiProvider);
    final filterTop = ref.watch(ecFilterTopProvider);
    final logHistoryMap = {for (var log in allLogs) log.uniqueCode: log};
    final ecLogIds = allRecords.map((r) => r.logHistoryId).whereType<String>().toSet();
    final ecLogs = allLogs.where((log) => log.sourceType == 'Estratto Conto' || ecLogIds.contains(log.uniqueCode)).toList();
    final ospitiLogs = ecLogs.where((log) => log.fileName.toUpperCase().contains('OSPITI')).toList();
    final ospitiLogCodes = ospitiLogs.expand((l) => [l.uniqueCode, l.fileName]).toSet();
    final topLogs = ecLogs.where((log) => log.fileName.toUpperCase().contains('TOP')).toList();
    final topLogCodes = topLogs.expand((l) => [l.uniqueCode, l.fileName]).toSet();

    final selectedTrasferta = ref.watch(ecSelectedTrasfertaProvider);
    final selectedImporto = ref.watch(ecSelectedImportoProvider);
    final selectedSocieta = ref.watch(ecSelectedSocietaProvider);
    final startDate = ref.watch(ecStartDateProvider);
    final endDate = ref.watch(ecEndDateProvider);
    final selectedTipi = ref.watch(ecSelectedTipiServizioProvider);
    final selectedTipiDip = ref.watch(ecSelectedTipiDipendenteProvider);
    final incrocioSapFilter = ref.watch(ecIncrocioSapFilterProvider);
    final sapMatchFilter = ref.watch(ecSapMatchFilterProvider);
    final selectedLogHistoryIds = ref.watch(ecSelectedLogHistoryIdsProvider);
    final sortAscending = ref.watch(ecSortAscendingProvider);
    final currentPage = ref.watch(ecPageProvider);
    final expandAll = ref.watch(ecExpandAllProvider);

    String? selectedLogFileName;
    if (selectedLogHistoryIds.length == 1) {
      for (final log in allLogs) {
        if (log.uniqueCode == selectedLogHistoryIds.first) {
          selectedLogFileName = log.fileName;
          break;
        }
      }
    }

    final dictionaries = ref.watch(dictionaryProvider);
    final dictionaryMap = {
      for (final entry in dictionaries)
        entry.code.trim().toUpperCase(): entry.value.trim()
    };

    final anagrafiche = ref.watch(anagraficaProvider);
    final Map<String, String> anagraficheMap = {};
    void registerName(String? rawCid, String? rawName) {
      final cid = (rawCid ?? '').trim();
      final name = (rawName ?? '').trim();
      if (cid.isNotEmpty && name.isNotEmpty) {
        anagraficheMap.putIfAbsent(cid, () => name);
        anagraficheMap.putIfAbsent(cid.padLeft(8, '0'), () => name);
        anagraficheMap.putIfAbsent(cid.replaceFirst(RegExp(r'^0+'), ''), () => name);
      }
    }

    for (final a in anagrafiche) {
      registerName(a.cid, a.nominativo);
    }
    for (final ame in allAmexRecords) {
      registerName(ame.cid, ame.nomeViaggiatore);
    }
    for (final sap in allSapRecords) {
      registerName(sap.cid, sap.nomeDipendente);
    }
    for (final ec in allRecords) {
      registerName(ec.cid, ec.nomePasseggero);
    }

    final Map<String, String> cidToTipoDipMap = {};
    for (var a in anagrafiche) {
      final cid = (a.cid ?? '').trim();
      final tipo = (a.tipoDip ?? '').trim().toUpperCase();
      if (cid.isNotEmpty && tipo.isNotEmpty) {
        cidToTipoDipMap[cid] = tipo;
        cidToTipoDipMap[cid.padLeft(8, '0')] = tipo;
        cidToTipoDipMap[cid.replaceAll(RegExp(r'^0+'), '')] = tipo;
      }
    }
    for (final s in allSapRecords) {
      final cid = s.cid.trim();
      final tipo = s.tipoDipendente.trim().toUpperCase();
      if (cid.isNotEmpty && tipo.isNotEmpty) {
        cidToTipoDipMap.putIfAbsent(cid, () => tipo);
        cidToTipoDipMap.putIfAbsent(cid.padLeft(8, '0'), () => tipo);
        cidToTipoDipMap.putIfAbsent(cid.replaceAll(RegExp(r'^0+'), ''), () => tipo);
      }
    }
    for (final c in allContabileRecords) {
      final cid = c.cid.trim();
      final tipo = c.tipoDipendente.trim().toUpperCase();
      if (cid.isNotEmpty && tipo.isNotEmpty) {
        cidToTipoDipMap.putIfAbsent(cid, () => tipo);
        cidToTipoDipMap.putIfAbsent(cid.padLeft(8, '0'), () => tipo);
        cidToTipoDipMap.putIfAbsent(cid.replaceAll(RegExp(r'^0+'), ''), () => tipo);
      }
    }

    final Map<String, String> trasfertaToTipoDipMap = {};
    for (final s in allSapRecords) {
      final key = _cleanT(s.numeroTrasferta);
      final tipo = s.tipoDipendente.trim().toUpperCase();
      if (key.isNotEmpty && tipo.isNotEmpty) {
        trasfertaToTipoDipMap.putIfAbsent(key, () => tipo);
      }
    }
    for (final c in allContabileRecords) {
      final key = _cleanT(c.numeroTrasferta);
      final tipo = c.tipoDipendente.trim().toUpperCase();
      if (key.isNotEmpty && tipo.isNotEmpty) {
        trasfertaToTipoDipMap.putIfAbsent(key, () => tipo);
      }
    }

    String getTipoDip(EstrattoConto r) {
      final cleanCid = r.cid.trim();
      if (cleanCid.isNotEmpty) {
        final tipo = cidToTipoDipMap[cleanCid] ??
            cidToTipoDipMap[cleanCid.padLeft(8, '0')] ??
            cidToTipoDipMap[cleanCid.replaceAll(RegExp(r'^0+'), '')];
        if (tipo != null && tipo.isNotEmpty) return tipo;
      }
      final cleanTr = _cleanT(r.numeroTrasferta);
      if (cleanTr.isNotEmpty) {
        final tipo = trasfertaToTipoDipMap[cleanTr];
        if (tipo != null && tipo.isNotEmpty) return tipo;
      }
      return '';
    }

    const pageSize = 50;
    final isCompactList = MediaQuery.of(context).size.width < 1100;
    final isVeryCompact = MediaQuery.of(context).size.width < 900;
    final isUltraCompact = MediaQuery.of(context).size.width < 700;

    if (allRecords.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.account_balance_wallet_outlined,
              size: 64,
              color: Theme.of(context).colorScheme.primary.withAlpha(50),
            ),
            const SizedBox(height: 16),
            Text(
              'NESSUN ESTRATTO CONTO CARICATO',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w200,
                letterSpacing: 1.5,
                color: Colors.grey.shade600,
              ),
            ),
            const SizedBox(height: 8),
            const Text('Vai nella sezione "Carica File" per iniziare.'),
          ],
        ),
      );
    }

    final activeFiltersCount = [
      selectedTrasferta != null,
      selectedImporto != null && selectedImporto.trim().isNotEmpty,
      selectedSocieta != null,
      startDate != null,
      endDate != null,
      selectedTipi.isNotEmpty,
      selectedTipiDip.isNotEmpty,
      incrocioSapFilter != EcIncrocioSapFilter.all,
      sapMatchFilter != EcSapMatchFilter.all,
      selectedLogHistoryIds.isNotEmpty,
      filterOspiti,
      filterTop,
    ].where((e) => e).length;

    // Filtra record Estratto Conto di base
    final filteredRecords = allRecords.where((r) {
      if (filterOspiti && (r.logHistoryId == null || !ospitiLogCodes.contains(r.logHistoryId))) return false;
      if (filterTop && (r.logHistoryId == null || !topLogCodes.contains(r.logHistoryId))) return false;
      if (selectedLogHistoryIds.isNotEmpty && !selectedLogHistoryIds.contains(r.logHistoryId)) return false;
      if (selectedSocieta != null && r.ragioneSociale != selectedSocieta) return false;
      if (selectedTipi.isNotEmpty && !selectedTipi.contains(r.tipoServizio)) return false;
      if (selectedTipiDip.isNotEmpty) {
        final tipo = getTipoDip(r);
        if (!selectedTipiDip.contains(tipo)) return false;
      }

      if (selectedImporto != null && selectedImporto.trim().isNotEmpty) {
        var query = selectedImporto.trim().replaceAll(' ', '').replaceAll('€', '');
        if (query.contains(',') && query.contains('.')) {
          query = query.replaceAll('.', '').replaceAll(',', '.');
        } else {
          query = query.replaceAll(',', '.');
        }
        final importoStr = r.totaleServizio.toStringAsFixed(2);
        if (!importoStr.contains(query)) return false;
      }

      // Filtro Data Bolla
      if (startDate != null || endDate != null) {
        try {
          final parts = r.dataBolla.split('/');
          if (parts.length == 3) {
            final date = DateTime(int.parse(parts[2]), int.parse(parts[1]), int.parse(parts[0]));
            if (startDate != null && date.isBefore(startDate)) return false;
            if (endDate != null && date.isAfter(endDate)) return false;
          }
        } catch (_) {}
      }

      return true;
    }).toList();

    // Mappe di lookup O(1) per riscontro SAP ed AMEX
    final Map<String, List<TracciatoSap>> sapMapByCleanedT = {};
    for (final s in allSapRecords) {
      final key = _cleanT(s.numeroTrasferta);
      if (key.isNotEmpty && _isValidTrasferta(s.numeroTrasferta)) {
        sapMapByCleanedT.putIfAbsent(key, () => []).add(s);
      }
    }

    final Map<String, TrasferteSap> trasferteSapMap = {};
    for (final ts in allTrasferteSap) {
      final key = _cleanT(ts.numeroTrasferta);
      if (key.isNotEmpty && _isValidTrasferta(ts.numeroTrasferta)) {
        trasferteSapMap.putIfAbsent(key, () => ts);
      }
    }

    bool hasSapIncrocioForT(String t) {
      if (filterOspiti || !_isValidTrasferta(t)) return false;
      final clean = _cleanT(t);
      if (clean.isEmpty) return false;
      final sapList = sapMapByCleanedT[clean];
      if (sapList != null && sapList.isNotEmpty) return true;
      return trasferteSapMap.containsKey(clean);
    }

    final Map<String, List<EstrattoAmex>> amexMapByT = {};
    for (final a in allAmexRecords) {
      final numTr = a.numeroTrasferta?.trim();
      if (numTr != null && numTr.isNotEmpty && _isValidTrasferta(numTr)) {
        amexMapByT.putIfAbsent(numTr, () => []).add(a);
      }
    }

    // Raggruppamento primario per trasferta basato su Estratto Conto
    final Map<String, List<EstrattoConto>> groupedRecords = {};
    for (final record in filteredRecords) {
      final t = record.numeroTrasferta.trim().isEmpty ? 'SENZA TRASFERTA' : record.numeroTrasferta.trim();
      groupedRecords.putIfAbsent(t, () => []).add(record);
    }

    var trasferte = groupedRecords.keys.toList();

    // Filtro Ricerca testuale
    if (selectedTrasferta != null && selectedTrasferta.trim().isNotEmpty) {
      final query = selectedTrasferta.toLowerCase().trim();
      if (groupedRecords.containsKey('SENZA TRASFERTA')) {
        final matchingOrphans = groupedRecords['SENZA TRASFERTA']!.where((r) {
          final name = anagraficheMap[r.cid.trim()] ?? '';
          final sourceFile = logHistoryMap[r.logHistoryId]?.fileName ?? '';
          return r.cid.toLowerCase().contains(query) ||
              name.toLowerCase().contains(query) ||
              r.bolla.toLowerCase().contains(query) ||
              r.descrizioneServizio.toLowerCase().contains(query) ||
              r.fornitore.toLowerCase().contains(query) ||
              sourceFile.toLowerCase().contains(query);
        }).toList();
        if (matchingOrphans.isEmpty) {
          groupedRecords.remove('SENZA TRASFERTA');
        } else {
          groupedRecords['SENZA TRASFERTA'] = matchingOrphans;
        }
      }

      trasferte = trasferte.where((t) {
        if (!groupedRecords.containsKey(t)) return false;
        if (t.toLowerCase().contains(query)) return true;
        final list = groupedRecords[t] ?? [];
        return list.any((r) {
          final name = anagraficheMap[r.cid.trim()] ?? '';
          final sourceFile = logHistoryMap[r.logHistoryId]?.fileName ?? '';
          return r.cid.toLowerCase().contains(query) ||
              name.toLowerCase().contains(query) ||
              r.bolla.toLowerCase().contains(query) ||
              r.descrizioneServizio.toLowerCase().contains(query) ||
              r.fornitore.toLowerCase().contains(query) ||
              sourceFile.toLowerCase().contains(query);
        });
      }).toList();
    }

    // Filtro Incrocio SAP
    if (incrocioSapFilter != EcIncrocioSapFilter.all) {
      trasferte = trasferte.where((t) {
        final hasIncrocio = hasSapIncrocioForT(t);
        if (incrocioSapFilter == EcIncrocioSapFilter.matched && !hasIncrocio) return false;
        if (incrocioSapFilter == EcIncrocioSapFilter.notMatched && hasIncrocio) return false;
        return true;
      }).toList();
    }

    // Filtro Quadratura SAP
    if (sapMatchFilter != EcSapMatchFilter.all) {
      trasferte = trasferte.where((t) {
        final list = groupedRecords[t] ?? [];
        final tEC = list.fold<double>(0, (sum, r) => sum + r.totaleServizio);
        final sapList = (!filterOspiti && _isValidTrasferta(t)) ? (sapMapByCleanedT[_cleanT(t)] ?? const []) : const <TracciatoSap>[];

        if (sapMatchFilter == EcSapMatchFilter.missing) {
          return sapList.isEmpty;
        }

        if (sapList.isEmpty) return false;
        final tSap = sapList.fold<double>(0, (sum, s) => sum + s.importo);
        final isMatching = (tEC - tSap).abs() < 0.01;

        if (sapMatchFilter == EcSapMatchFilter.match) return isMatching;
        if (sapMatchFilter == EcSapMatchFilter.diff) return !isMatching;
        return true;
      }).toList();
    }

    // Ordinamento trasferte
    trasferte.sort((a, b) => sortAscending ? a.compareTo(b) : b.compareTo(a));

    // Calcolo statistiche globali (Single-pass O(N))
    double globalEC = 0.0;
    double globalPositiveEC = 0.0;
    double globalSap = 0.0;
    double globalAmex = 0.0;
    int ospitiRecordsCount = 0;
    int topRecordsCount = 0;
    int totalRecordsCount = 0;
    int totalPositiveRecordsCount = 0;

    final processedSapKeys = <String>{};
    final processedAmexKeys = <String>{};

    for (final t in trasferte) {
      final list = groupedRecords[t] ?? [];
      totalRecordsCount += list.length;
      for (final r in list) {
        globalEC += r.totaleServizio;
        if (r.totaleServizio > 0.001) {
          totalPositiveRecordsCount++;
          globalPositiveEC += r.totaleServizio;
        }
        if (r.logHistoryId != null && ospitiLogCodes.contains(r.logHistoryId)) {
          ospitiRecordsCount++;
        }
        if (r.logHistoryId != null && topLogCodes.contains(r.logHistoryId)) {
          topRecordsCount++;
        }
      }

      if (_isValidTrasferta(t) && !filterOspiti) {
        final clean = _cleanT(t);
        if (processedSapKeys.add(clean)) {
          final sapList = sapMapByCleanedT[clean] ?? const [];
          for (final s in sapList) {
            globalSap += s.importo;
          }
        }

        if (processedAmexKeys.add(t)) {
          final amexList = amexMapByT[t] ?? const [];
          for (final a in amexList) {
            globalAmex += a.importoLordo ?? 0;
          }
        }
      }
    }

    final totalPages = (trasferte.length / pageSize).ceil();
    final safePage = (currentPage >= totalPages && totalPages > 0) ? 0 : currentPage;
    final startIndex = (safePage * pageSize).clamp(0, trasferte.length);
    final endIndex = (startIndex + pageSize).clamp(0, trasferte.length);
    final paginatedTrasferte = trasferte.sublist(startIndex, endIndex);

    // Società e Tipi disponibili per filtri
    final availableSocieta = allRecords
        .map((r) => r.ragioneSociale)
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList()
      ..sort();

    final availableTipi = allRecords
        .map((r) => r.tipoServizio)
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList()
      ..sort();

    final Set<String> detectedTipiDip = {};
    for (final r in allRecords) {
      final t = getTipoDip(r);
      if (t.isNotEmpty) detectedTipiDip.add(t);
    }
    final dictTipoDip = dictionaries
        .where((d) => d.category == 'tipo_dipendente')
        .map((d) => d.code.trim().toUpperCase())
        .where((c) => c.isNotEmpty);
    if (detectedTipiDip.isEmpty) {
      detectedTipiDip.addAll(dictTipoDip.isNotEmpty ? dictTipoDip : const {'DR', 'IM', 'QD', 'RS'});
    } else {
      detectedTipiDip.addAll(dictTipoDip);
    }
    final availableTipiDip = detectedTipiDip.toList()..sort();

    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      endDrawer: _buildFilterDrawer(
        context,
        ref,
        availableSocieta,
        availableTipi,
        availableTipiDip,
        dictionaryMap,
        ecLogs,
        ospitiLogs,
        topLogs,
      ),
      floatingActionButton: filteredRecords.isNotEmpty
          ? FloatingActionButton(
              onPressed: () => _exportToExcel(
                trasferte,
                groupedRecords,
                filterOspiti ? const [] : allSapRecords,
                filterOspiti ? const [] : allAmexRecords,
                filterOspiti ? const [] : allContabileRecords,
                anagraficheMap,
                logHistoryMap,
                trasferte.expand((t) => groupedRecords[t] ?? <EstrattoConto>[]).toList(),
                isOspitiFilter: filterOspiti,
                isTopFilter: filterTop,
              ),
              backgroundColor: Colors.green.shade700,
              foregroundColor: Colors.white,
              tooltip: 'Esporta in Excel',
              child: const Icon(Icons.table_view_rounded),
            )
          : null,
      body: Column(
        children: [
          // HEADER CON RICERCA E AZIONI RAPIDE
          Container(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(12),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 8),
                // BARRA AZIONI E RICERCA
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: 48,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.search, color: Colors.grey, size: 20),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextField(
                                controller: _trasfertaController,
                                decoration: const InputDecoration(
                                  hintText: 'Cerca per trasferta, CID, nominativo, bolla, file...',
                                  border: InputBorder.none,
                                  isDense: true,
                                ),
                                style: const TextStyle(fontSize: 14),
                                onChanged: (value) {
                                  ref.read(ecSelectedTrasfertaProvider.notifier).state = value.isEmpty ? null : value;
                                  ref.read(ecPageProvider.notifier).state = 0;
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Pulsante rapido Espandi/Comprimi tutti
                    OutlinedButton.icon(
                      onPressed: () {
                        ref.read(ecExpandAllProvider.notifier).state = !expandAll;
                      },
                      icon: Icon(
                        expandAll ? Icons.unfold_less : Icons.unfold_more,
                        size: 18,
                      ),
                      label: Text(
                        expandAll ? 'Comprimi' : 'Espandi',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        side: BorderSide(color: Colors.grey.shade300),
                        foregroundColor: Colors.grey.shade800,
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Pulsante rapido File OSPITI
                    Tooltip(
                      message: ospitiLogs.isNotEmpty
                          ? 'Filtra i record dai ${ospitiLogs.length} file contenenti la parola "OSPITI"'
                          : 'Nessun file Estratto Conto contiene "OSPITI" nel nome',
                      child: OutlinedButton.icon(
                        onPressed: () {
                          ref.read(ecFilterOspitiProvider.notifier).state = !filterOspiti;
                          ref.read(ecPageProvider.notifier).state = 0;
                        },
                        icon: Icon(
                          filterOspiti ? Icons.check_circle_rounded : Icons.people_alt_outlined,
                          size: 18,
                        ),
                        label: Text('File OSPITI (${ospitiLogs.length})'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          backgroundColor: filterOspiti ? Colors.orange.shade700 : Colors.white,
                          foregroundColor: filterOspiti ? Colors.white : (ospitiLogs.isNotEmpty ? Colors.orange.shade900 : Colors.grey),
                          side: BorderSide(
                            color: filterOspiti ? Colors.orange.shade700 : (ospitiLogs.isNotEmpty ? Colors.orange.shade300 : Colors.grey.shade300),
                            width: filterOspiti ? 1.5 : 1,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Pulsante rapido File TOP
                    Tooltip(
                      message: topLogs.isNotEmpty
                          ? 'Filtra i record dai ${topLogs.length} file contenenti la parola "TOP"'
                          : 'Nessun file Estratto Conto contiene "TOP" nel nome',
                      child: OutlinedButton.icon(
                        onPressed: () {
                          ref.read(ecFilterTopProvider.notifier).state = !filterTop;
                          ref.read(ecPageProvider.notifier).state = 0;
                        },
                        icon: Icon(
                          filterTop ? Icons.check_circle_rounded : Icons.star_rounded,
                          size: 18,
                        ),
                        label: Text('File TOP (${topLogs.length})'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          backgroundColor: filterTop ? Colors.teal.shade700 : Colors.white,
                          foregroundColor: filterTop ? Colors.white : (topLogs.isNotEmpty ? Colors.teal.shade900 : Colors.grey),
                          side: BorderSide(
                            color: filterTop ? Colors.teal.shade700 : (topLogs.isNotEmpty ? Colors.teal.shade300 : Colors.grey.shade300),
                            width: filterTop ? 1.5 : 1,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Tasto Filtri avanzati
                    Builder(
                      builder: (context) => Stack(
                        clipBehavior: Clip.none,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => Scaffold.of(context).openEndDrawer(),
                            icon: const Icon(Icons.filter_list_rounded),
                            label: const Text('Filtri'),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              side: BorderSide(color: activeFiltersCount > 0 ? SkyTheme.timBlue : Colors.grey.shade300),
                              foregroundColor: activeFiltersCount > 0 ? SkyTheme.timBlue : Colors.grey.shade700,
                            ),
                          ),
                          if (activeFiltersCount > 0)
                            Positioned(
                              top: -8,
                              right: -8,
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: const BoxDecoration(color: SkyTheme.timBlue, shape: BoxShape.circle),
                                child: Text(
                                  '$activeFiltersCount',
                                  style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                // ACTIVE FILTER CHIPS
                if (activeFiltersCount > 0) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 40,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        if (selectedTrasferta != null)
                          _buildFilterChip('Cerca: "$selectedTrasferta"', () {
                            ref.read(ecSelectedTrasfertaProvider.notifier).state = null;
                            _trasfertaController.clear();
                          }),
                        if (selectedImporto != null && selectedImporto.trim().isNotEmpty)
                          _buildFilterChip('Importo: "$selectedImporto"', () {
                            ref.read(ecSelectedImportoProvider.notifier).state = null;
                            ref.read(ecPageProvider.notifier).state = 0;
                            _importoController.clear();
                          }),
                        if (selectedSocieta != null)
                          _buildFilterChip('Società: $selectedSocieta', () => ref.read(ecSelectedSocietaProvider.notifier).state = null),
                        if (startDate != null)
                          _buildFilterChip('Dal: ${startDate.day}/${startDate.month}/${startDate.year}', () => ref.read(ecStartDateProvider.notifier).state = null),
                        if (endDate != null)
                          _buildFilterChip('Al: ${endDate.day}/${endDate.month}/${endDate.year}', () => ref.read(ecEndDateProvider.notifier).state = null),
                        if (selectedTipi.isNotEmpty)
                          _buildFilterChip('Tipi: ${selectedTipi.length}', () => ref.read(ecSelectedTipiServizioProvider.notifier).state = {}),
                        if (selectedTipiDip.isNotEmpty)
                          _buildFilterChip(
                            selectedTipiDip.length == 1
                                ? 'Tipo Dip: ${selectedTipiDip.first}'
                                : 'Tipo Dip: ${selectedTipiDip.length} selezionati',
                            () => ref.read(ecSelectedTipiDipendenteProvider.notifier).state = {},
                          ),
                        if (incrocioSapFilter != EcIncrocioSapFilter.all)
                          _buildFilterChip(
                            incrocioSapFilter == EcIncrocioSapFilter.matched
                                ? 'Incrocio SAP: Incrociati'
                                : 'Incrocio SAP: Non Incrociati',
                            () => ref.read(ecIncrocioSapFilterProvider.notifier).state = EcIncrocioSapFilter.all,
                          ),
                        if (sapMatchFilter != EcSapMatchFilter.all)
                          _buildFilterChip(
                            sapMatchFilter == EcSapMatchFilter.match
                                ? 'Riscontro SAP: Quadrati (OK)'
                                : (sapMatchFilter == EcSapMatchFilter.diff ? 'Riscontro SAP: Discrepanze (KO)' : 'Riscontro SAP: Assenti'),
                            () => ref.read(ecSapMatchFilterProvider.notifier).state = EcSapMatchFilter.all,
                          ),
                        if (selectedLogHistoryIds.isNotEmpty)
                          _buildFilterChip(
                            selectedLogFileName != null ? 'File: $selectedLogFileName' : 'File: ${selectedLogHistoryIds.length} selezionati',
                            () => ref.read(ecSelectedLogHistoryIdsProvider.notifier).state = {},
                          ),
                        if (filterOspiti)
                          _buildFilterChip(
                            'File OSPITI (${ospitiLogs.length} file)',
                            () {
                              ref.read(ecFilterOspitiProvider.notifier).state = false;
                              ref.read(ecPageProvider.notifier).state = 0;
                            },
                          ),
                        if (filterTop)
                          _buildFilterChip(
                            'File TOP (${topLogs.length} file)',
                            () {
                              ref.read(ecFilterTopProvider.notifier).state = false;
                              ref.read(ecPageProvider.notifier).state = 0;
                            },
                          ),
                        TextButton(
                          onPressed: () => _resetAllFilters(ref),
                          child: const Text('Reset tutto', style: TextStyle(fontSize: 12, color: Colors.red)),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),

          // DASHBOARD STATS SUMMARY
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey.shade100.withAlpha(120),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final card1 = _buildSummaryCard(
                    title: 'TOTALE ESTRATTI CONTO',
                    value: _formatAmount(globalEC),
                    subtitle: 'Solo positivi (> 0 €): ${_formatAmount(globalPositiveEC)}',
                    icon: Icons.folder_open_rounded,
                    color: SkyTheme.timBlue,
                    bgLightColor: SkyTheme.timBlue.withAlpha(20),
                  );
                  final card2 = _buildSummaryCard(
                    title: 'RECORD ESTRATTI CONTO',
                    value: '${_formatCount(totalRecordsCount)} record',
                    subtitle: 'Positivi (> 0 €): ${_formatCount(totalPositiveRecordsCount)} / ${_formatCount(allPositiveCount)}',
                    icon: Icons.receipt_long_rounded,
                    color: Colors.teal.shade700,
                    bgLightColor: Colors.teal.shade50,
                  );
                  final diffAmex = filterOspiti ? 0.0 : globalEC - globalAmex;
                  final card3 = _buildSummaryCard(
                    title: 'TOTALE AMEX',
                    value: _formatAmount(globalAmex),
                    subtitle: filterOspiti ? 'Filtro OSPITI attivo' : 'Discrepanza: ${_formatAmount(diffAmex)}',
                    icon: Icons.credit_card_rounded,
                    color: (filterOspiti || diffAmex.abs() < 0.01) ? Colors.orange.shade800 : Colors.red.shade700,
                    bgLightColor: Colors.orange.shade50,
                  );
                  final diffSap = filterOspiti ? 0.0 : globalEC - globalSap;
                  final card4 = _buildSummaryCard(
                    title: 'TOTALE SAP',
                    value: _formatAmount(globalSap),
                    subtitle: filterOspiti ? 'Filtro OSPITI attivo' : 'Discrepanza: ${_formatAmount(diffSap)}',
                    icon: Icons.analytics_outlined,
                    color: (filterOspiti || diffSap.abs() < 0.01) ? Colors.green.shade800 : Colors.red.shade700,
                    bgLightColor: Colors.green.shade50,
                  );

                  if (constraints.maxWidth >= 1200) {
                    return Row(
                      children: [
                        Expanded(child: card1),
                        const SizedBox(width: 12),
                        Expanded(child: card2),
                        const SizedBox(width: 12),
                        Expanded(child: card3),
                        const SizedBox(width: 12),
                        Expanded(child: card4),
                      ],
                    );
                  } else {
                    return Row(
                      children: [
                        IconButton(
                          onPressed: () {
                            if (_statsScrollController.hasClients) {
                              _statsScrollController.animateTo(
                                (_statsScrollController.offset - 200).clamp(0, _statsScrollController.position.maxScrollExtent),
                                duration: const Duration(milliseconds: 300),
                                curve: Curves.easeInOut,
                              );
                            }
                          },
                          icon: const Icon(Icons.chevron_left_rounded, color: SkyTheme.timBlue),
                          hoverColor: SkyTheme.timBlue.withAlpha(20),
                        ),
                        Expanded(
                          child: SingleChildScrollView(
                            controller: _statsScrollController,
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                SizedBox(width: 280, child: card1),
                                const SizedBox(width: 12),
                                SizedBox(width: 280, child: card2),
                                const SizedBox(width: 12),
                                SizedBox(width: 280, child: card3),
                                const SizedBox(width: 12),
                                SizedBox(width: 280, child: card4),
                              ],
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () {
                            if (_statsScrollController.hasClients) {
                              _statsScrollController.animateTo(
                                (_statsScrollController.offset + 200).clamp(0, _statsScrollController.position.maxScrollExtent),
                                duration: const Duration(milliseconds: 300),
                                curve: Curves.easeInOut,
                              );
                            }
                          },
                          icon: const Icon(Icons.chevron_right_rounded, color: SkyTheme.timBlue),
                          hoverColor: SkyTheme.timBlue.withAlpha(20),
                        ),
                      ],
                    );
                  }
                },
              ),
            ),
          ),

          // BANNER INFORMATIVO FILE OSPITI SE ATTIVO
          if (filterOspiti)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
              child: Material(
                color: Colors.orange.shade50,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: Colors.orange.shade300),
                ),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.orange.shade100,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(Icons.people_alt_outlined, color: Colors.orange.shade900, size: 20),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'FILTRO OSPITI ATTIVO • $ospitiRecordsCount RECORD DA ${ospitiLogs.length} FILE',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: Colors.orange.shade900,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                                if (_isOspitiInfoExpanded) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    ospitiLogs.isNotEmpty
                                        ? 'Record estratti esclusivamente dai file contenenti la parola "OSPITI":'
                                        : 'Nessun file Estratto Conto caricato contiene la parola "OSPITI" nel nome.',
                                    style: TextStyle(fontSize: 11, color: Colors.orange.shade900.withAlpha(220)),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (ospitiLogs.isNotEmpty)
                            TextButton.icon(
                              onPressed: () {
                                setState(() {
                                  _isOspitiInfoExpanded = !_isOspitiInfoExpanded;
                                });
                              },
                              icon: Icon(
                                _isOspitiInfoExpanded ? Icons.expand_less : Icons.expand_more,
                                size: 18,
                                color: Colors.orange.shade900,
                              ),
                              label: Text(
                                _isOspitiInfoExpanded ? 'Nascondi file' : 'Mostra file (${ospitiLogs.length})',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.orange.shade900,
                                ),
                              ),
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                backgroundColor: Colors.orange.shade100.withAlpha(160),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                            ),
                          const SizedBox(width: 8),
                          IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            color: Colors.orange.shade900,
                            onPressed: () {
                              ref.read(ecFilterOspitiProvider.notifier).state = false;
                              ref.read(ecPageProvider.notifier).state = 0;
                            },
                            tooltip: 'Disattiva filtro OSPITI',
                          ),
                        ],
                      ),
                      if (_isOspitiInfoExpanded && ospitiLogs.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: ospitiLogs.map((log) {
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.orange.shade200),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.orange.withAlpha(20),
                                    blurRadius: 4,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.description_outlined, size: 14, color: Colors.orange.shade800),
                                  const SizedBox(width: 6),
                                  Text(
                                    log.fileName,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.black87,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.orange.shade100,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '${log.totalRecords} record',
                                      style: TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.orange.shade900,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),

          // BANNER INFORMATIVO FILE TOP SE ATTIVO
          if (filterTop)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
              child: Material(
                color: Colors.teal.shade50,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: Colors.teal.shade300),
                ),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.teal.shade100,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(Icons.star_rounded, color: Colors.teal.shade900, size: 20),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'FILTRO TOP ATTIVO • $topRecordsCount RECORD DA ${topLogs.length} FILE',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: Colors.teal.shade900,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                                if (_isTopInfoExpanded) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    topLogs.isNotEmpty
                                        ? 'Record estratti esclusivamente dai file contenenti la parola "TOP":'
                                        : 'Nessun file Estratto Conto caricato contiene la parola "TOP" nel nome.',
                                    style: TextStyle(fontSize: 11, color: Colors.teal.shade900.withAlpha(220)),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (topLogs.isNotEmpty)
                            TextButton.icon(
                              onPressed: () {
                                setState(() {
                                  _isTopInfoExpanded = !_isTopInfoExpanded;
                                });
                              },
                              icon: Icon(
                                _isTopInfoExpanded ? Icons.expand_less : Icons.expand_more,
                                size: 18,
                                color: Colors.teal.shade900,
                              ),
                              label: Text(
                                _isTopInfoExpanded ? 'Nascondi file' : 'Mostra file (${topLogs.length})',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.teal.shade900,
                                ),
                              ),
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                backgroundColor: Colors.teal.shade100.withAlpha(160),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                            ),
                          const SizedBox(width: 8),
                          IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            color: Colors.teal.shade900,
                            onPressed: () {
                              ref.read(ecFilterTopProvider.notifier).state = false;
                              ref.read(ecPageProvider.notifier).state = 0;
                            },
                            tooltip: 'Disattiva filtro TOP',
                          ),
                        ],
                      ),
                      if (_isTopInfoExpanded && topLogs.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: topLogs.map((log) {
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.teal.shade200),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.teal.withAlpha(20),
                                    blurRadius: 4,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.description_outlined, size: 14, color: Colors.teal.shade800),
                                  const SizedBox(width: 6),
                                  Text(
                                    log.fileName,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.black87,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.teal.shade100,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '${log.totalRecords} record',
                                      style: TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.teal.shade900,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),

          // LISTA A CARD PER TRASFERTA (STILE CONTROLLI TRASFERTE)
          Expanded(
            child: paginatedTrasferte.isEmpty
                ? Center(
                    child: Text(
                      'Nessuna trasferta corrisponde ai filtri selezionati.',
                      style: TextStyle(color: Colors.grey.shade600, fontSize: 15),
                    ),
                  )
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    itemCount: paginatedTrasferte.length,
                    itemBuilder: (context, index) {
                      final numeroTrasferta = paginatedTrasferte[index];
                      final recordsTrasferta = groupedRecords[numeroTrasferta] ?? [];
                      final totaleEC = recordsTrasferta.fold<double>(0, (sum, r) => sum + r.totaleServizio);

                      final isValidT = _isValidTrasferta(numeroTrasferta);
                      final cleanT = _cleanT(numeroTrasferta);
                      final sapForTrasferta = (isValidT && !filterOspiti)
                          ? (sapMapByCleanedT[cleanT] ?? const [])
                          : const <TracciatoSap>[];
                      final tsForTrasferta = (isValidT && !filterOspiti)
                          ? trasferteSapMap[cleanT]
                          : null;
                      final totaleSap = sapForTrasferta.fold<double>(0, (sum, s) => sum + s.importo);
                      final hasSapRecords = sapForTrasferta.isNotEmpty;
                      final hasSapOrder = tsForTrasferta != null;
                      final hasSap = hasSapRecords || hasSapOrder;
                      final isSapMatching = hasSapRecords && (totaleEC - totaleSap).abs() < 0.01;
                      final hasSapDiff = hasSapRecords && !isSapMatching;

                      final amexForTrasferta = (isValidT && !filterOspiti)
                          ? (amexMapByT[numeroTrasferta] ?? const [])
                          : const <EstrattoAmex>[];
                      final totaleAmex = amexForTrasferta.fold<double>(0, (sum, a) => sum + (a.importoLordo ?? 0));
                      final hasAmex = amexForTrasferta.isNotEmpty;
                      final isAmexMatching = hasAmex && (totaleEC - totaleAmex).abs() < 0.01;

                      final displayCid = recordsTrasferta.isNotEmpty ? recordsTrasferta.first.cid : '';

                      final Color statusBorderColor = hasSapDiff
                          ? Colors.red.shade300
                          : (isSapMatching ? Colors.green.shade300 : (hasSapOrder ? SkyTheme.timBlue.withAlpha(120) : Colors.grey.shade300));
                      final Color statusBgColor = hasSapDiff
                          ? Colors.red.shade50.withAlpha(50)
                          : (isSapMatching ? Colors.green.shade50.withAlpha(50) : (hasSapOrder ? Colors.blue.shade50.withAlpha(30) : Colors.grey.shade50.withAlpha(120)));

                      return Card(
                        margin: EdgeInsets.only(
                          bottom: isUltraCompact ? 6 : (isVeryCompact ? 8 : (isCompactList ? 12 : 16)),
                        ),
                        elevation: 1,
                        clipBehavior: Clip.antiAlias,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(isVeryCompact ? 10 : 14),
                          side: BorderSide(color: statusBorderColor),
                        ),
                        child: ExpansionTile(
                          key: Key('${numeroTrasferta}_$expandAll'),
                          initiallyExpanded: expandAll,
                          collapsedBackgroundColor: statusBgColor,
                          backgroundColor: Colors.white,
                          shape: const Border(),
                          collapsedShape: const Border(),
                          tilePadding: isUltraCompact
                              ? const EdgeInsets.symmetric(horizontal: 8, vertical: 4)
                              : (isVeryCompact
                                  ? const EdgeInsets.symmetric(horizontal: 12, vertical: 6)
                                  : const EdgeInsets.symmetric(horizontal: 16, vertical: 8)),
                          leading: Icon(
                            Icons.flight_takeoff,
                            color: isSapMatching ? Colors.green.shade700 : (hasSapDiff ? Colors.red.shade700 : SkyTheme.timBlue),
                            size: isVeryCompact ? 18 : 22,
                          ),
                          title: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: isUltraCompact ? 4 : (isVeryCompact ? 6 : 10),
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'Trasferta: $numeroTrasferta',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: isUltraCompact ? 10 : (isVeryCompact ? 12 : 14),
                                          color: Colors.black87,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Material(
                                        color: Colors.transparent,
                                        child: InkWell(
                                          borderRadius: BorderRadius.circular(4),
                                          onTap: () {
                                            Clipboard.setData(ClipboardData(text: numeroTrasferta));
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(
                                                content: Text('Trasferta $numeroTrasferta copiata negli appunti'),
                                                duration: const Duration(seconds: 1),
                                                backgroundColor: SkyTheme.timBlue,
                                              ),
                                            );
                                          },
                                          child: Padding(
                                            padding: const EdgeInsets.all(4.0),
                                            child: Icon(
                                              Icons.copy_rounded,
                                              size: isUltraCompact ? 10 : 12,
                                              color: Colors.grey.shade600,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    '|  CID: ${_formatCidWithName(displayCid, anagraficheMap)}',
                                    style: TextStyle(
                                      fontSize: isUltraCompact ? 9 : (isVeryCompact ? 11 : 12),
                                      fontWeight: FontWeight.w500,
                                      color: Colors.grey.shade700,
                                    ),
                                  ),
                                  // BADGE SAP
                                  if (hasSapRecords)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: isSapMatching ? Colors.green.shade50 : Colors.red.shade100,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: isSapMatching ? Colors.green.shade300 : Colors.red.shade300,
                                          width: 0.5,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            isSapMatching ? Icons.check_circle : Icons.warning_amber_rounded,
                                            size: 12,
                                            color: isSapMatching ? Colors.green.shade800 : Colors.red.shade800,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            isSapMatching
                                                ? 'SAP OK'
                                                : 'SAP DIFF: ${(totaleEC - totaleSap).toStringAsFixed(2)} €',
                                            style: TextStyle(
                                              fontSize: isUltraCompact ? 8 : 10,
                                              fontWeight: FontWeight.bold,
                                              color: isSapMatching ? Colors.green.shade800 : Colors.red.shade800,
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  else if (hasSapOrder)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: Colors.blue.shade50,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: Colors.blue.shade300, width: 0.5),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.assignment_turned_in, size: 12, color: Colors.blue.shade800),
                                          const SizedBox(width: 4),
                                          Text(
                                            'SAP ORDINE OK',
                                            style: TextStyle(
                                              fontSize: isUltraCompact ? 8 : 10,
                                              fontWeight: FontWeight.bold,
                                              color: Colors.blue.shade800,
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  else
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: Colors.grey.shade100,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: Colors.grey.shade300, width: 0.5),
                                      ),
                                      child: Text(
                                        'SAP ASSENTE',
                                        style: TextStyle(
                                          fontSize: isUltraCompact ? 8 : 10,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.grey.shade600,
                                        ),
                                      ),
                                    ),
                                  // BADGE AMEX (Arancione come in Controlli Trasferte)
                                  if (hasAmex)
                                    Builder(
                                      builder: (context) {
                                        final amexColor = isAmexMatching ? Colors.orange.shade800 : Colors.red.shade900;
                                        final amexBg = isAmexMatching ? Colors.orange.shade50 : Colors.red.shade50;

                                        return Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: amexBg,
                                            borderRadius: BorderRadius.circular(12),
                                            border: Border.all(color: isAmexMatching ? Colors.orange.shade200 : Colors.red.shade200),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                isAmexMatching ? Icons.credit_card_outlined : Icons.warning_amber_rounded,
                                                size: isUltraCompact ? 10 : 12,
                                                color: amexColor,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                isUltraCompact
                                                    ? (isAmexMatching ? 'AMEX OK' : 'AMEX: ${(totaleEC - totaleAmex).toStringAsFixed(2)}€')
                                                    : (isAmexMatching ? 'AMEX QUADRATA' : 'AMEX DISCREPANZA: ${(totaleEC - totaleAmex).toStringAsFixed(2)} €'),
                                                style: TextStyle(
                                                  fontSize: isUltraCompact ? 8 : 10,
                                                  fontWeight: FontWeight.bold,
                                                  color: amexColor,
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                                ],
                              ),
                            ],
                          ),
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '${totaleEC.toStringAsFixed(2)} €',
                                style: TextStyle(
                                  fontSize: isUltraCompact ? 11 : (isVeryCompact ? 13 : 15),
                                  fontWeight: FontWeight.bold,
                                  color: totaleEC < 0 ? Colors.red.shade700 : Colors.green.shade800,
                                ),
                              ),
                              Text(
                                '${recordsTrasferta.length} ${recordsTrasferta.length == 1 ? "record" : "record"}',
                                style: TextStyle(
                                  fontSize: isUltraCompact ? 8 : 10,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                            ],
                          ),
                          children: [
                            // 1. ELENCO RECORD ESTRATTO CONTO (MASTER)
                            ...recordsTrasferta.map((record) {
                              final sourceFile = logHistoryMap[record.logHistoryId]?.fileName ?? record.logHistoryId ?? '-';
                              final isOspiti = sourceFile.toUpperCase().contains('OSPITI');
                              final matchedSap = sapForTrasferta.where((s) => (s.importo - record.totaleServizio).abs() < 0.01).firstOrNull;

                              return Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: isVeryCompact ? 12 : 20,
                                  vertical: isVeryCompact ? 8 : 12,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  border: Border(
                                    left: BorderSide(
                                      color: isOspiti ? Colors.orange.shade600 : SkyTheme.timBlue,
                                      width: 4,
                                    ),
                                    bottom: BorderSide(color: Colors.grey.shade100),
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      Icons.receipt_long_outlined,
                                      size: isVeryCompact ? 16 : 20,
                                      color: isOspiti ? Colors.orange.shade800 : SkyTheme.timBlue,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  record.descrizioneServizio.isEmpty ? 'Servizio non specificato' : record.descrizioneServizio,
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: isUltraCompact ? 10 : (isVeryCompact ? 11 : 13),
                                                    color: Colors.black87,
                                                  ),
                                                ),
                                              ),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: SkyTheme.timBlue.withAlpha(20),
                                                  borderRadius: BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  record.tipoServizio,
                                                  style: const TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.bold,
                                                    color: SkyTheme.timBlue,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Wrap(
                                            spacing: 12,
                                            runSpacing: 4,
                                            children: [
                                              Text(
                                                'CID: ${_formatCidWithName(record.cid, anagraficheMap)}',
                                                style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
                                              ),
                                              Text(
                                                'Bolla: ${record.bolla}',
                                                style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
                                              ),
                                              if (record.fornitore.isNotEmpty)
                                                Text(
                                                  'Fornitore: ${record.fornitore}',
                                                  style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
                                                ),
                                              if (record.ragioneSociale.isNotEmpty)
                                                Text(
                                                  'Società: ${record.ragioneSociale}',
                                                  style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
                                                ),
                                              Text(
                                                'Data: ${record.dataBolla}',
                                                style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          // File sorgente chip e Badge Incrocio SAP
                                          Wrap(
                                            spacing: 8,
                                            runSpacing: 4,
                                            crossAxisAlignment: WrapCrossAlignment.center,
                                            children: [
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Icons.description_outlined,
                                                    size: 12,
                                                    color: isOspiti ? Colors.orange.shade800 : Colors.grey.shade600,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    'File: $sourceFile',
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      fontWeight: isOspiti ? FontWeight.bold : FontWeight.normal,
                                                      color: isOspiti ? Colors.orange.shade900 : Colors.grey.shade600,
                                                    ),
                                                  ),
                                                  if (isOspiti) ...[
                                                    const SizedBox(width: 6),
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                                      decoration: BoxDecoration(
                                                        color: Colors.orange.shade100,
                                                        borderRadius: BorderRadius.circular(4),
                                                      ),
                                                      child: Text(
                                                        'OSPITI',
                                                        style: TextStyle(
                                                          fontSize: 8,
                                                          fontWeight: FontWeight.bold,
                                                          color: Colors.orange.shade900,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                              if (matchedSap != null)
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: Colors.blue.shade50,
                                                    borderRadius: BorderRadius.circular(6),
                                                    border: Border.all(color: Colors.blue.shade200, width: 0.5),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: [
                                                      Icon(Icons.link, size: 10, color: Colors.blue.shade800),
                                                      const SizedBox(width: 4),
                                                      Text(
                                                        'Incrocio SAP (${matchedSap.tipoSpesaCodice.isNotEmpty ? matchedSap.tipoSpesaCodice : "OK"})',
                                                        style: TextStyle(
                                                          fontSize: 9,
                                                          fontWeight: FontWeight.bold,
                                                          color: Colors.blue.shade900,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          '${record.totaleServizio.toStringAsFixed(2)} €',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: isUltraCompact ? 10 : (isVeryCompact ? 11 : 13),
                                            color: record.totaleServizio < 0 ? Colors.red.shade700 : Colors.green.shade800,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        IconButton(
                                          icon: Icon(Icons.visibility_outlined, color: Colors.blue, size: isVeryCompact ? 16 : 18),
                                          onPressed: () => _showRecordDetails(
                                            context,
                                            record,
                                            logHistoryMap,
                                            matchedSap: matchedSap,
                                            matchedTs: tsForTrasferta,
                                          ),
                                          tooltip: 'Dettaglio Estratto Conto',
                                          constraints: const BoxConstraints(),
                                          padding: EdgeInsets.zero,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            }),

                            // 2. SEZIONE RECORD SAP (Grafica identica ad AMEX ma in verde)
                            if (hasSapRecords) ...[
                              Padding(
                                padding: EdgeInsets.fromLTRB(isVeryCompact ? 12 : 16, isVeryCompact ? 4 : 10, isVeryCompact ? 12 : 16, isVeryCompact ? 1 : 4),
                                child: Row(
                                  children: [
                                    Icon(Icons.business_outlined, size: isVeryCompact ? 10 : 14, color: Colors.green.shade800),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Record Tracciato SAP (${sapForTrasferta.length} voci • Totale: ${_formatAmount(totaleSap)})',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: isVeryCompact ? 9 : 11,
                                        color: Colors.green.shade800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              ...sapForTrasferta.map((sap) => Container(
                                margin: EdgeInsets.only(
                                  left: isVeryCompact ? 4 : 20,
                                  bottom: isVeryCompact ? 1 : 4,
                                  right: isVeryCompact ? 2 : 8,
                                ),
                                padding: EdgeInsets.symmetric(
                                  horizontal: isVeryCompact ? 10 : 16,
                                  vertical: isVeryCompact ? 2 : 6,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.green.shade50.withAlpha(150),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: Colors.green.shade100),
                                ),
                                child: Row(
                                  children: [
                                    Icon(Icons.business_outlined, size: isVeryCompact ? 10 : 14, color: Colors.green.shade700),
                                    const SizedBox(width: 8),
                                    Text(
                                      'SAP',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: Colors.green.shade700,
                                        fontSize: isVeryCompact ? 9 : 11,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            sap.tipoSpesaDescrizione.isEmpty ? sap.tipoSpesaCodice : sap.tipoSpesaDescrizione,
                                            style: TextStyle(
                                              fontSize: isVeryCompact ? 9 : 11,
                                              color: Colors.grey.shade800,
                                              fontWeight: FontWeight.w500,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          Text(
                                            'CID: ${_formatCidWithName(sap.cid, anagraficheMap)} • Data: ${sap.data}',
                                            style: TextStyle(
                                              fontSize: isVeryCompact ? 8 : 9,
                                              color: Colors.grey.shade600,
                                            ),
                                          ),
                                          const SizedBox(height: 1),
                                          Text(
                                            'Società: ${sap.societaCodice}${sap.progressivoGiustificativo != null && sap.progressivoGiustificativo!.isNotEmpty ? " • Progr.: ${sap.progressivoGiustificativo}" : ""}',
                                            style: TextStyle(fontSize: isVeryCompact ? 8 : 9, color: Colors.grey.shade600),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          '${sap.importo.toStringAsFixed(2)} €',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            color: sap.importo < 0 ? Colors.red.shade700 : Colors.green.shade800,
                                            fontSize: isVeryCompact ? 10 : 12,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        IconButton(
                                          icon: Icon(Icons.info_outline, color: Colors.green, size: isVeryCompact ? 12 : 16),
                                          onPressed: () => _showSapRecordDetails(context, sap),
                                          tooltip: 'Dettaglio SAP',
                                          constraints: const BoxConstraints(),
                                          padding: const EdgeInsets.all(4),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              )),
                            ],
                            if (tsForTrasferta != null) ...[
                              Container(
                                margin: EdgeInsets.only(
                                  left: isVeryCompact ? 4 : 20,
                                  bottom: isVeryCompact ? 1 : 4,
                                  right: isVeryCompact ? 2 : 8,
                                ),
                                padding: EdgeInsets.symmetric(
                                  horizontal: isVeryCompact ? 10 : 16,
                                  vertical: isVeryCompact ? 2 : 6,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.green.shade50.withAlpha(100),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: Colors.green.shade200),
                                ),
                                child: Row(
                                  children: [
                                    Icon(Icons.assignment_turned_in_outlined, size: isVeryCompact ? 10 : 14, color: Colors.green.shade800),
                                    const SizedBox(width: 8),
                                    Text(
                                      'ORDINE SAP',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: Colors.green.shade800,
                                        fontSize: isVeryCompact ? 9 : 11,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Trasferta: ${tsForTrasferta.numeroTrasferta}',
                                            style: TextStyle(
                                              fontSize: isVeryCompact ? 9 : 11,
                                              color: Colors.grey.shade800,
                                              fontWeight: FontWeight.w500,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          Text(
                                            'Dipendente: ${_formatCidWithName(tsForTrasferta.cid, anagraficheMap)}',
                                            style: TextStyle(
                                              fontSize: isVeryCompact ? 8 : 9,
                                              color: Colors.grey.shade600,
                                            ),
                                          ),
                                          const SizedBox(height: 1),
                                          Text(
                                            'Periodo: ${tsForTrasferta.dataInizioTrasferta} - ${tsForTrasferta.dataFineTrasferta}',
                                            style: TextStyle(fontSize: isVeryCompact ? 8 : 9, color: Colors.grey.shade600),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],

                            // 3. SEZIONE RECORD AMEX (Grafica identica a Controlli Trasferte)
                            if (hasAmex) ...[
                              Padding(
                                padding: EdgeInsets.fromLTRB(isVeryCompact ? 12 : 16, isVeryCompact ? 4 : 10, isVeryCompact ? 12 : 16, isVeryCompact ? 1 : 4),
                                child: Row(
                                  children: [
                                    Icon(Icons.credit_card_outlined, size: isVeryCompact ? 10 : 14, color: Colors.orange.shade800),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Record Estratto AMEX (${amexForTrasferta.length} voci • Totale: ${_formatAmount(totaleAmex)})',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: isVeryCompact ? 9 : 11,
                                        color: Colors.orange.shade800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              ...amexForTrasferta.map((amex) => Container(
                                margin: EdgeInsets.only(
                                  left: isVeryCompact ? 4 : 20,
                                  bottom: isVeryCompact ? 1 : 4,
                                  right: isVeryCompact ? 2 : 8,
                                ),
                                padding: EdgeInsets.symmetric(
                                  horizontal: isVeryCompact ? 10 : 16,
                                  vertical: isVeryCompact ? 2 : 6,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.orange.shade50.withAlpha(150),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: Colors.orange.shade100),
                                ),
                                child: Row(
                                  children: [
                                    Icon(Icons.payment_outlined, size: isVeryCompact ? 10 : 14, color: Colors.orange.shade700),
                                    const SizedBox(width: 8),
                                    Text(
                                      'AMEX',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: Colors.orange.shade700,
                                        fontSize: isVeryCompact ? 9 : 11,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            amex.nomeEsercizio ?? amex.nomeFornitore ?? 'Esercizio non specificato',
                                            style: TextStyle(
                                              fontSize: isVeryCompact ? 9 : 11,
                                              color: Colors.grey.shade800,
                                              fontWeight: FontWeight.w500,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          Text(
                                            'CID: ${_formatCidWithName(amex.cid ?? "", anagraficheMap)} • Bolla: ${amex.bolla ?? "-"}',
                                            style: TextStyle(
                                              fontSize: isVeryCompact ? 8 : 9,
                                              color: Colors.grey.shade600,
                                            ),
                                          ),
                                          const SizedBox(height: 1),
                                          Text(
                                            'Data: ${amex.dataTransazione ?? "-"} • Fornitore: ${amex.nomeFornitore ?? "-"}',
                                            style: TextStyle(fontSize: isVeryCompact ? 8 : 9, color: Colors.grey.shade600),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          '${(amex.importoLordo ?? 0).toStringAsFixed(2)} €',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            color: Colors.orange.shade800,
                                            fontSize: isVeryCompact ? 10 : 12,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        IconButton(
                                          icon: Icon(Icons.credit_card_outlined, color: Colors.orange, size: isVeryCompact ? 12 : 16),
                                          onPressed: () => _showAmexRecordDetails(context, amex),
                                          tooltip: 'Dettaglio AMEX',
                                          constraints: const BoxConstraints(),
                                          padding: const EdgeInsets.all(4),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              )),
                            ],

                            // FOOTER DI TRASFERTA (RIEPILOGO TOTALI IDENTICO A CONTROLLI TRASFERTE)
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: isVeryCompact ? 8 : 20,
                                vertical: isVeryCompact ? 4 : 10,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade50,
                                borderRadius: const BorderRadius.only(
                                  bottomLeft: Radius.circular(16),
                                  bottomRight: Radius.circular(16),
                                ),
                                border: Border(
                                  top: BorderSide(color: Colors.grey.shade200, width: 1),
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'RIEPILOGO TOTALI',
                                        style: TextStyle(
                                          fontSize: isVeryCompact ? 7 : 9,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.grey.shade600,
                                          letterSpacing: 1.2,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Wrap(
                                        spacing: isVeryCompact ? 8 : 20,
                                        runSpacing: 4,
                                        children: [
                                          _buildTotalIndicator('Estratto Conto', totaleEC, SkyTheme.timBlue, isVeryCompact: isVeryCompact),
                                          if (hasSap)
                                            _buildTotalIndicator('SAP', totaleSap, Colors.green.shade700, isVeryCompact: isVeryCompact),
                                          if (hasAmex)
                                            _buildTotalIndicator('AMEX', totaleAmex, Colors.orange.shade700, isVeryCompact: isVeryCompact),
                                        ],
                                      ),
                                    ],
                                  ),
                                  Builder(
                                    builder: (context) {
                                      final diffSap = totaleEC - totaleSap;
                                      final diffAmex = totaleEC - totaleAmex;
                                      final isAllMatching = (!hasSap || isSapMatching) && (!hasAmex || isAmexMatching);

                                      if (isAllMatching) {
                                        return Container(
                                          padding: EdgeInsets.symmetric(
                                            horizontal: isVeryCompact ? 6 : 12,
                                            vertical: isVeryCompact ? 2 : 6,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.green.shade50,
                                            borderRadius: BorderRadius.circular(16),
                                            border: Border.all(color: Colors.green.shade200),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.check_circle, color: Colors.green.shade700, size: isVeryCompact ? 12 : 16),
                                              const SizedBox(width: 6),
                                              Text(
                                                'QUADRATO',
                                                style: TextStyle(
                                                  color: Colors.green.shade700,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: isVeryCompact ? 8 : 11,
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      } else {
                                        List<String> labels = [];
                                        if (hasSap && !isSapMatching) labels.add('SAP: ${diffSap.toStringAsFixed(2)} €');
                                        if (hasAmex && !isAmexMatching) labels.add('AMEX: ${diffAmex.toStringAsFixed(2)} €');

                                        return Container(
                                          padding: EdgeInsets.symmetric(
                                            horizontal: isVeryCompact ? 6 : 12,
                                            vertical: isVeryCompact ? 2 : 6,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.red.shade50,
                                            borderRadius: BorderRadius.circular(16),
                                            border: Border.all(color: Colors.red.shade200),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.warning_amber_rounded, color: Colors.red.shade700, size: isVeryCompact ? 12 : 16),
                                              const SizedBox(width: 6),
                                              Text(
                                                'DISCREPANZA: ${labels.join(" | ")}',
                                                style: TextStyle(
                                                  color: Colors.red.shade700,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: isVeryCompact ? 8 : 11,
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),

          // PAGINATION
          if (totalPages > 1)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 16.0),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withAlpha(12),
                      blurRadius: 10,
                      offset: const Offset(0, -2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      onPressed: currentPage > 0
                          ? () {
                              ref.read(ecPageProvider.notifier).state--;
                              if (_scrollController.hasClients) {
                                _scrollController.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
                              }
                            }
                          : null,
                      icon: const Icon(Icons.chevron_left),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Pagina ${currentPage + 1} di $totalPages',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      onPressed: currentPage < totalPages - 1
                          ? () {
                              ref.read(ecPageProvider.notifier).state++;
                              if (_scrollController.hasClients) {
                                _scrollController.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
                              }
                            }
                          : null,
                      icon: const Icon(Icons.chevron_right),
                    ),
                    Container(
                      height: 24,
                      width: 1,
                      color: Colors.grey.shade300,
                      margin: const EdgeInsets.symmetric(horizontal: 16),
                    ),
                    Text(
                      'Totale trasferte: ${trasferte.length}',
                      style: const TextStyle(
                        color: SkyTheme.timBlue,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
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

  void _resetAllFilters(WidgetRef ref) {
    ref.read(ecSelectedTrasfertaProvider.notifier).state = null;
    ref.read(ecSelectedImportoProvider.notifier).state = null;
    ref.read(ecSelectedSocietaProvider.notifier).state = null;
    ref.read(ecStartDateProvider.notifier).state = null;
    ref.read(ecEndDateProvider.notifier).state = null;
    ref.read(ecSelectedTipiServizioProvider.notifier).state = {};
    ref.read(ecSelectedTipiDipendenteProvider.notifier).state = {};
    ref.read(ecIncrocioSapFilterProvider.notifier).state = EcIncrocioSapFilter.all;
    ref.read(ecSapMatchFilterProvider.notifier).state = EcSapMatchFilter.all;
    ref.read(ecSelectedLogHistoryIdsProvider.notifier).state = {};
    ref.read(ecFilterOspitiProvider.notifier).state = false;
    ref.read(ecFilterTopProvider.notifier).state = false;
    ref.read(ecPageProvider.notifier).state = 0;
    _trasfertaController.clear();
    _importoController.clear();
  }

  Widget _buildFilterChip(String label, VoidCallback onDeleted) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InputChip(
        label: Text(label, style: const TextStyle(fontSize: 11)),
        onDeleted: onDeleted,
        deleteIconColor: Colors.red.shade400,
        backgroundColor: SkyTheme.timBlue.withAlpha(20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        side: BorderSide(color: SkyTheme.timBlue.withAlpha(50)),
      ),
    );
  }

  Widget _buildFilterDrawer(
    BuildContext context,
    WidgetRef ref,
    List<String> societa,
    List<String> availableTipi,
    List<String> availableTipiDip,
    Map<String, String> dictionaryMap,
    List<LogHistory> ecLogs,
    List<LogHistory> ospitiLogs,
    List<LogHistory> topLogs,
  ) {
    final filterOspiti = ref.watch(ecFilterOspitiProvider);
    final filterTop = ref.watch(ecFilterTopProvider);
    return Drawer(
      width: 350,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(20, 44, 20, 20),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [SkyTheme.timRed, Color(0xFF9E0007)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(20),
                bottomRight: Radius.circular(20),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(30),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.filter_alt_outlined, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 12),
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'FILTRI AVANZATI',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        letterSpacing: 0.5,
                      ),
                    ),
                    Text(
                      'Affina la tua ricerca',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 10,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white, size: 18),
                  onPressed: () => Navigator.pop(context),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white.withAlpha(20),
                    padding: const EdgeInsets.all(6),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                _buildDrawerSectionTitle('PERIODI BOLLA'),
                const SizedBox(height: 12),
                _buildDatePickerFilter(
                  'Data Inizio',
                  ref.watch(ecStartDateProvider),
                  (val) => ref.read(ecStartDateProvider.notifier).state = val,
                ),
                const SizedBox(height: 12),
                _buildDatePickerFilter(
                  'Data Fine',
                  ref.watch(ecEndDateProvider),
                  (val) => ref.read(ecEndDateProvider.notifier).state = val,
                ),
                const SizedBox(height: 32),
                _buildDrawerSectionTitle('VALORI'),
                const SizedBox(height: 12),
                _buildImportoFilterField(context, ref),
                const SizedBox(height: 32),
                _buildDrawerSectionTitle('ANAGRAFICA & SOCIETÀ'),
                const SizedBox(height: 12),
                _buildFilterDropdown<String?>(
                  'Società',
                  ref.watch(ecSelectedSocietaProvider),
                  societa,
                  (val) => ref.read(ecSelectedSocietaProvider.notifier).state = val,
                  icon: Icons.business,
                ),
                const SizedBox(height: 24),
                _buildChipsMultiSelectFilter(
                  'Tipo Dipendente',
                  ref.watch(ecSelectedTipiDipendenteProvider),
                  availableTipiDip,
                  (val) {
                    final current = ref.read(ecSelectedTipiDipendenteProvider);
                    final next = Set<String>.from(current);
                    if (next.contains(val)) {
                      next.remove(val);
                    } else {
                      next.add(val);
                    }
                    ref.read(ecSelectedTipiDipendenteProvider.notifier).state = next;
                    ref.read(ecPageProvider.notifier).state = 0;
                  },
                  icon: Icons.badge_outlined,
                  labelMap: dictionaryMap,
                ),
                const SizedBox(height: 24),
                _buildChipsMultiSelectFilter(
                  'Tipo Servizio',
                  ref.watch(ecSelectedTipiServizioProvider),
                  availableTipi,
                  (val) {
                    final current = ref.read(ecSelectedTipiServizioProvider);
                    final next = Set<String>.from(current);
                    if (next.contains(val)) {
                      next.remove(val);
                    } else {
                      next.add(val);
                    }
                    ref.read(ecSelectedTipiServizioProvider.notifier).state = next;
                  },
                  icon: Icons.layers_outlined,
                ),
                const SizedBox(height: 32),
                _buildDrawerSectionTitle('INCROCI CON SAP'),
                const SizedBox(height: 12),
                _buildChoiceFilter<EcIncrocioSapFilter>(
                  ref.watch(ecIncrocioSapFilterProvider),
                  {
                    EcIncrocioSapFilter.all: 'Tutti',
                    EcIncrocioSapFilter.matched: 'Incrociati SAP',
                    EcIncrocioSapFilter.notMatched: 'Non Incrociati',
                  },
                  (val) {
                    ref.read(ecIncrocioSapFilterProvider.notifier).state = val;
                    ref.read(ecPageProvider.notifier).state = 0;
                  },
                ),
                const SizedBox(height: 24),
                _buildDrawerSectionTitle('QUADRATURA IMPORTI SAP'),
                const SizedBox(height: 12),
                _buildChoiceFilter<EcSapMatchFilter>(
                  ref.watch(ecSapMatchFilterProvider),
                  {
                    EcSapMatchFilter.all: 'Tutte',
                    EcSapMatchFilter.match: 'Quadrati (OK)',
                    EcSapMatchFilter.diff: 'Discrepanze (KO)',
                    EcSapMatchFilter.missing: 'SAP Assente',
                  },
                  (val) {
                    ref.read(ecSapMatchFilterProvider.notifier).state = val;
                    ref.read(ecPageProvider.notifier).state = 0;
                  },
                ),
                const SizedBox(height: 32),
                _buildDrawerSectionTitle('FILE CARICATI'),
                const SizedBox(height: 12),
                _buildFileSelectionTrigger(
                  context,
                  'Seleziona File',
                  ref.watch(ecSelectedLogHistoryIdsProvider),
                  ecLogs,
                  (next) {
                    ref.read(ecSelectedLogHistoryIdsProvider.notifier).state = next;
                  },
                  icon: Icons.insert_drive_file_outlined,
                ),
                const SizedBox(height: 32),
                _buildDrawerSectionTitle('FILTRO OSPITI'),
                const SizedBox(height: 12),
                Material(
                  color: filterOspiti ? Colors.orange.shade50 : Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: filterOspiti ? Colors.orange.shade300 : Colors.grey.shade200),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      SwitchListTile(
                        activeTrackColor: Colors.orange.shade600,
                        title: const Text('Solo File OSPITI', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                        subtitle: Text(
                          'Mostra solo record dai file con "OSPITI" (${ospitiLogs.length} file)',
                          style: const TextStyle(fontSize: 11),
                        ),
                        value: filterOspiti,
                        onChanged: (val) {
                          ref.read(ecFilterOspitiProvider.notifier).state = val;
                          ref.read(ecPageProvider.notifier).state = 0;
                        },
                      ),
                      if (ospitiLogs.isNotEmpty) ...[
                        const Divider(height: 1),
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'File OSPITI rilevati:',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.black87),
                              ),
                              const SizedBox(height: 8),
                              ...ospitiLogs.map((log) => Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Row(
                                      children: [
                                        const Icon(Icons.description_outlined, size: 14, color: Colors.deepOrange),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                log.fileName,
                                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              Text(
                                                '${log.totalRecords} record • ${log.date.day}/${log.date.month}/${log.date.year}',
                                                style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  )),
                            ],
                          ),
                        ),
                      ] else ...[
                        const Padding(
                          padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: Text(
                            'Nessun file Estratto Conto contiene la parola "OSPITI" nel nome.',
                            style: TextStyle(fontSize: 11, fontStyle: FontStyle.italic, color: Colors.grey),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _buildDrawerSectionTitle('FILTRO TOP'),
                const SizedBox(height: 12),
                Material(
                  color: filterTop ? Colors.teal.shade50 : Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: filterTop ? Colors.teal.shade300 : Colors.grey.shade200),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      SwitchListTile(
                        activeTrackColor: Colors.teal.shade600,
                        title: const Text('Solo File TOP', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                        subtitle: Text(
                          'Mostra solo record dai file con "TOP" (${topLogs.length} file)',
                          style: const TextStyle(fontSize: 11),
                        ),
                        value: filterTop,
                        onChanged: (val) {
                          ref.read(ecFilterTopProvider.notifier).state = val;
                          ref.read(ecPageProvider.notifier).state = 0;
                        },
                      ),
                      if (topLogs.isNotEmpty) ...[
                        const Divider(height: 1),
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'File TOP rilevati:',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.black87),
                              ),
                              const SizedBox(height: 8),
                              ...topLogs.map((log) => Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Row(
                                      children: [
                                        Icon(Icons.description_outlined, size: 14, color: Colors.teal.shade800),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                log.fileName,
                                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              Text(
                                                '${log.totalRecords} record • ${log.date.day}/${log.date.month}/${log.date.year}',
                                                style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  )),
                            ],
                          ),
                        ),
                      ] else ...[
                        const Padding(
                          padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: Text(
                            'Nessun file Estratto Conto contiene la parola "TOP" nel nome.',
                            style: TextStyle(fontSize: 11, fontStyle: FontStyle.italic, color: Colors.grey),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _resetAllFilters(ref),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      foregroundColor: Colors.red,
                      side: const BorderSide(color: Colors.red),
                    ),
                    child: const Text('RESET FILTRI'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      backgroundColor: SkyTheme.timBlue,
                      foregroundColor: Colors.white,
                    ),
                    child: const Text('APPLICA'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImportoFilterField(BuildContext context, WidgetRef ref) {
    final currentImporto = ref.watch(ecSelectedImportoProvider);
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        children: [
          const Icon(Icons.euro_symbol_rounded, color: Colors.grey, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _importoController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
              decoration: const InputDecoration(
                hintText: 'Filtra per importo (es. 125,50 o -50)...',
                border: InputBorder.none,
                isDense: true,
              ),
              style: const TextStyle(fontSize: 14),
              onChanged: (value) {
                ref.read(ecSelectedImportoProvider.notifier).state = value.trim().isEmpty ? null : value;
                ref.read(ecPageProvider.notifier).state = 0;
              },
            ),
          ),
          if (currentImporto != null && currentImporto.trim().isNotEmpty)
            IconButton(
              icon: const Icon(Icons.clear, size: 18, color: Colors.grey),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              onPressed: () {
                _importoController.clear();
                ref.read(ecSelectedImportoProvider.notifier).state = null;
                ref.read(ecPageProvider.notifier).state = 0;
              },
            ),
        ],
      ),
    );
  }

  Widget _buildChipsMultiSelectFilter(
    String label,
    Set<String> selectedValues,
    List<String> options,
    Function(String) onToggle, {
    IconData? icon,
    Map<String, String>? labelMap,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: SkyTheme.timBlue),
              const SizedBox(width: 8),
            ],
            Text(
              label,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black87),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: options.map((opt) {
            final isSelected = selectedValues.contains(opt);
            final displayLabel = labelMap != null
                ? (labelMap[opt.toUpperCase()] ?? opt)
                : opt;
            final chipText = (labelMap != null && opt != displayLabel)
                ? '$opt - $displayLabel'
                : (opt.isEmpty ? '-' : opt);
            return FilterChip(
              label: Text(chipText),
              selected: isSelected,
              onSelected: (_) => onToggle(opt),
              selectedColor: SkyTheme.timBlue.withAlpha(40),
              checkmarkColor: SkyTheme.timBlue,
              labelStyle: TextStyle(
                color: isSelected ? SkyTheme.timBlue : Colors.black87,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                fontSize: 12,
              ),
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(
                  color: isSelected ? SkyTheme.timBlue : Colors.grey.shade300,
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildChoiceFilter<T>(
    T selected,
    Map<T, String> options,
    Function(T) onChanged,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(10),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: options.entries.map((entry) {
          final isSelected = selected == entry.key;
          return Expanded(
            child: GestureDetector(
              onTap: () => onChanged(entry.key),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: isSelected ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: Colors.black.withAlpha(10),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Text(
                  entry.value,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    color: isSelected ? SkyTheme.timBlue : Colors.grey.shade600,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildFilterDropdown<T>(
    String label,
    T selectedValue,
    List<T> items,
    Function(T?) onChanged, {
    IconData? icon,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: SkyTheme.timBlue),
              const SizedBox(width: 8),
            ],
            Text(
              label,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black87),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.grey.shade300),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<T>(
              value: selectedValue,
              isExpanded: true,
              hint: Text('Tutti', style: TextStyle(fontSize: 13, color: Colors.grey.shade500)),
              items: [
                DropdownMenuItem<T>(
                  value: null,
                  child: const Text('Tutti', style: TextStyle(fontSize: 13)),
                ),
                ...items.map((item) {
                  return DropdownMenuItem<T>(
                    value: item,
                    child: Text(item?.toString() ?? '', style: const TextStyle(fontSize: 13)),
                  );
                }),
              ],
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDatePickerFilter(String label, DateTime? value, Function(DateTime?) onChanged) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: Colors.grey.shade300),
      ),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        title: Text(
          value != null ? '${value.day}/${value.month}/${value.year}' : label,
          style: TextStyle(
            fontSize: 13,
            color: value != null ? Colors.black87 : Colors.grey.shade500,
            fontFamily: 'TIMSans',
          ),
        ),
        trailing: value != null
            ? IconButton(
                icon: const Icon(Icons.clear, size: 16, color: Colors.grey),
                onPressed: () => onChanged(null),
              )
            : const Icon(Icons.calendar_today_outlined, size: 16, color: Colors.grey),
        onTap: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate: value ?? DateTime.now(),
            firstDate: DateTime(2020),
            lastDate: DateTime(2030),
            builder: (context, child) {
              return Theme(
                data: Theme.of(context).copyWith(
                  colorScheme: const ColorScheme.light(
                    primary: SkyTheme.timBlue,
                    onPrimary: Colors.white,
                    onSurface: Colors.black87,
                  ),
                ),
                child: child!,
              );
            },
          );
          if (picked != null) {
            onChanged(picked);
          }
        },
      ),
    );
  }

  Widget _buildFileSelectionTrigger(
    BuildContext context,
    String label,
    Set<String> selectedCodes,
    List<LogHistory> availableLogs,
    Function(Set<String>) onChanged, {
    IconData? icon,
  }) {
    final count = selectedCodes.length;
    return InkWell(
      onTap: () {
        showDialog(
          context: context,
          builder: (ctx) => FileSelectionDialog(
            logs: availableLogs,
            initialSelected: selectedCodes,
            onSelectedChanged: onChanged,
          ),
        );
      },
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: count > 0 ? SkyTheme.timBlue : Colors.grey.shade300,
            width: count > 0 ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18, color: count > 0 ? SkyTheme.timBlue : Colors.grey.shade600),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Text(
                count == 0
                    ? 'Tutti i file (${availableLogs.length})'
                    : '$count file selezionat${count == 1 ? "o" : "i"}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: count > 0 ? FontWeight.bold : FontWeight.normal,
                  color: count > 0 ? SkyTheme.timBlue : Colors.black87,
                ),
              ),
            ),
            const Icon(Icons.arrow_drop_down, color: Colors.grey),
          ],
        ),
      ),
    );
  }

  Widget _buildDrawerSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.bold,
        color: SkyTheme.timBlue,
        letterSpacing: 1.2,
      ),
    );
  }

  Widget _buildSummaryCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
    required Color bgLightColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade100),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(3),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: bgLightColor,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade600,
                    letterSpacing: 0.2,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: color == SkyTheme.timRed ? Colors.black87 : color,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.grey.shade600,
                    fontWeight: FontWeight.w500,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatCount(int count) {
    final s = count.toString();
    final buffer = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(s[i]);
    }
    return buffer.toString();
  }

  String _formatAmount(double amount, [String currency = '€']) {
    final isNeg = amount < 0;
    final absVal = amount.abs();
    final parts = absVal.toStringAsFixed(2).split('.');
    final whole = parts[0];
    final decimals = parts[1];

    final RegExp reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    final String formattedWhole = whole.replaceAllMapped(reg, (Match match) => '${match[1]}.');

    return '${isNeg ? "-" : ""}$formattedWhole,$decimals $currency';
  }

  void _showRecordDetails(
    BuildContext context, 
    EstrattoConto record, 
    Map<String, LogHistory> logHistoryMap, {
    TracciatoSap? matchedSap,
    TrasferteSap? matchedTs,
  }) {
    final sourceFile = logHistoryMap[record.logHistoryId]?.fileName ?? record.logHistoryId ?? '-';
    showDialog(
      context: context,
      builder: (context) {
        return Dialog(
          backgroundColor: Colors.grey.shade50,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // HEADER
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.purple.shade700, Colors.purple.shade900],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withAlpha(40),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Icon(Icons.account_balance_wallet_outlined, color: Colors.white, size: 28),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'DETTAGLIO ESTRATTO CONTO',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 18,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Bolla: ${record.bolla}',
                              style: TextStyle(
                                color: Colors.white.withAlpha(200),
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close, color: Colors.white),
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white.withAlpha(20),
                        ),
                      ),
                    ],
                  ),
                ),

                // CONTENT
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        _buildDetailSection('Anagrafica', Icons.person_outline, Colors.purple.shade700, [
                          _buildDetailRow('CID', record.cid),
                          _buildDetailRow('Passeggero', record.nomePasseggero),
                          _buildDetailRow('Società', record.ragioneSociale),
                          _buildDetailRow('Trasferta', record.numeroTrasferta),
                        ]),
                        if (matchedSap != null || matchedTs != null) ...[
                          const SizedBox(height: 24),
                          _buildDetailSection('Incrocio SAP', Icons.sync_alt, Colors.blue.shade700, [
                            _buildDetailRow('Stato Incrocio', matchedSap != null ? 'Riscontrato con spesa SAP' : 'Presenza ordine trasferta SAP'),
                            if (matchedSap != null) ...[
                              _buildDetailRow('Spesa SAP', matchedSap.tipoSpesaDescrizione.isNotEmpty ? matchedSap.tipoSpesaDescrizione : matchedSap.tipoSpesaCodice),
                              _buildDetailRow('Importo SAP', '${matchedSap.importo.toStringAsFixed(2)} €', isHighlight: true, highlightColor: Colors.blue.shade700),
                              _buildDetailRow('Data SAP', matchedSap.data),
                              _buildDetailRow('Società SAP', matchedSap.societaCodice),
                            ],
                            if (matchedTs != null) ...[
                              _buildDetailRow('Ordine Trasferta SAP', matchedTs.numeroTrasferta),
                              _buildDetailRow('Periodo SAP', '${matchedTs.dataInizioTrasferta} - ${matchedTs.dataFineTrasferta}'.trim()),
                            ],
                          ]),
                        ],
                        const SizedBox(height: 24),
                        _buildDetailSection('Dettagli Servizio', Icons.receipt_long_outlined, Colors.purple.shade700, [
                          _buildDetailRow('Tipo Servizio', record.tipoServizio),
                          _buildDetailRow('Descrizione', record.descrizioneServizio),
                          _buildDetailRow('Fornitore', record.fornitore),
                          _buildDetailRow('Itinerario', record.itinerario),
                        ]),
                        const SizedBox(height: 24),
                        _buildDetailSection('Origine & File', Icons.insert_drive_file_outlined, Colors.purple.shade700, [
                          _buildDetailRow('File Sorgente', sourceFile),
                          _buildDetailRow('Riga File', '${record.sourceFileLine ?? '-'}'),
                        ]),
                        const SizedBox(height: 24),
                        _buildDetailSection('Contabilità', Icons.payments_outlined, Colors.purple.shade700, [
                          _buildDetailRow('Importo Servizio', '${record.importoServizio.toStringAsFixed(2)} €'),
                          _buildDetailRow('Tasse', '${record.tasse.toStringAsFixed(2)} €'),
                          _buildDetailRow('Fee', '${record.fee.toStringAsFixed(2)} €'),
                          _buildDetailRow('Totale Servizio', '${record.totaleServizio.toStringAsFixed(2)} €', isHighlight: true, highlightColor: Colors.purple.shade700),
                          _buildDetailRow('Bolla', record.bolla, copyable: true),
                          _buildDetailRow('Data Bolla', record.dataBolla),
                          _buildDetailRow('Competenza', record.dataCompetenza),
                        ]),
                      ],
                    ),
                  ),
                ),

                // ACTIONS
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.purple.shade700,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        elevation: 0,
                      ),
                      child: const Text('CHIUDI', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildDetailSection(String title, IconData icon, Color color, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 0, 12),
          child: Row(
            children: [
              Icon(icon, size: 14, color: color.withAlpha(180)),
              const SizedBox(width: 8),
              Text(
                title.toUpperCase(),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: color.withAlpha(180),
                  letterSpacing: 1.2,
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.shade200),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(5),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            children: children,
          ),
        ),
      ],
    );
  }

  Widget _buildDetailRow(
    String label,
    String value, {
    bool isHighlight = false,
    Color? highlightColor,
    bool copyable = false,
  }) {
    final displayValue = value.trim().isEmpty ? '-' : value;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: TextStyle(
                color: Colors.grey.shade500,
                fontSize: 13,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            flex: 3,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Expanded(
                  child: Text(
                    displayValue,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontWeight: isHighlight ? FontWeight.bold : FontWeight.w600,
                      color: isHighlight ? (highlightColor ?? Colors.purple.shade700) : Colors.black87,
                      fontSize: 14,
                    ),
                  ),
                ),
                if (copyable && displayValue != '-') ...[
                  const SizedBox(width: 8),
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(4),
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: displayValue.trim()));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('$label ${displayValue.trim()} copiato negli appunti'),
                            duration: const Duration(seconds: 1),
                            backgroundColor: SkyTheme.timBlue,
                          ),
                        );
                      },
                      child: const Tooltip(
                        message: 'Copia',
                        child: Padding(
                          padding: EdgeInsets.all(4.0),
                          child: Icon(Icons.copy_rounded, size: 14, color: Colors.grey),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTotalIndicator(String label, double value, Color color, {bool isVeryCompact = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: isVeryCompact ? 8 : 10,
            color: Colors.grey.shade600,
          ),
        ),
        Text(
          _formatAmount(value),
          style: TextStyle(
            fontSize: isVeryCompact ? 11 : 13,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }

  void _showAmexRecordDetails(BuildContext context, EstrattoAmex record) {
    showDialog(
      context: context,
      builder: (context) {
        return Dialog(
          backgroundColor: Colors.grey.shade50,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 550, maxHeight: 800),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // HEADER
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.orange, Color(0xFFE65100)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withAlpha(40),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Icon(Icons.credit_card_outlined, color: Colors.white, size: 28),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'DETTAGLIO TRANSAZIONE AMEX',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 18,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'ID: ${record.idTransazione ?? "-"}',
                              style: TextStyle(
                                color: Colors.white.withAlpha(200),
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close, color: Colors.white, size: 20),
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white.withAlpha(20),
                          padding: const EdgeInsets.all(6),
                        ),
                      ),
                    ],
                  ),
                ),
                // CONTENT
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildDetailSection('Anagrafica', Icons.info_outline, Colors.blue, [
                          _buildDetailRow('CID', record.cid ?? '-'),
                          _buildDetailRow('Numero Trasferta', record.numeroTrasferta ?? '-'),
                          _buildDetailRow('Bolla (Trasformata)', record.bolla ?? '-', copyable: true),
                          _buildDetailRow('Bolla Originale', record.bollaOriginale ?? '-', copyable: true),
                          _buildDetailRow('Nome Viaggiatore', record.nomeViaggiatore ?? '-'),
                          _buildDetailRow('Conto', record.conto ?? '-'),
                          _buildDetailRow('Numero di conto', record.numeroConto ?? '-'),
                        ]),
                        const SizedBox(height: 24),
                        _buildDetailSection('Economia', Icons.euro_symbol, Colors.green, [
                          _buildDetailRow('Importo Lordo', '${record.importoLordo?.toStringAsFixed(2) ?? "0.00"} €', isHighlight: true, highlightColor: Colors.green.shade700),
                          _buildDetailRow('Importo Netto', '${record.importoNetto?.toStringAsFixed(2) ?? "0.00"} €'),
                          _buildDetailRow('Valuta', record.valuta ?? '-'),
                        ]),
                        const SizedBox(height: 24),
                        _buildDetailSection('Dati Transazione', Icons.payment_outlined, Colors.purple, [
                          _buildDetailRow('Data Transazione', record.dataTransazione ?? '-'),
                          _buildDetailRow('Fornitore', record.nomeFornitore ?? '-'),
                          _buildDetailRow('Esercizio', record.nomeEsercizio ?? '-'),
                          _buildDetailRow('Agenzia Viaggi', record.agenziaViaggi ?? '-'),
                        ]),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: () => Navigator.pop(context),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.orange.shade800,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          ),
                          child: const Text('CHIUDI', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showSapRecordDetails(BuildContext context, TracciatoSap record) {
    showDialog(
      context: context,
      builder: (context) {
        return Dialog(
          backgroundColor: Colors.grey.shade50,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 550, maxHeight: 800),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // HEADER
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.green.shade700, Colors.green.shade900],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withAlpha(40),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Icon(Icons.analytics_outlined, color: Colors.white, size: 28),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'DETTAGLIO RECORD SAP',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 18,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Trasferta: ${record.numeroTrasferta}',
                              style: TextStyle(
                                color: Colors.white.withAlpha(200),
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close, color: Colors.white, size: 20),
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white.withAlpha(20),
                          padding: const EdgeInsets.all(6),
                        ),
                      ),
                    ],
                  ),
                ),
                // CONTENT
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildDetailSection('Dipendente', Icons.person_outline, Colors.green.shade700, [
                          _buildDetailRow('CID', record.cid),
                          _buildDetailRow('Nome', record.nomeDipendente),
                          _buildDetailRow('Tipo', record.tipoDipendente),
                          _buildDetailRow('Classe Retr.', record.classeRetributiva),
                        ]),
                        const SizedBox(height: 24),
                        _buildDetailSection('Società e Trasferta', Icons.business_outlined, Colors.green.shade700, [
                          _buildDetailRow('Società', '${record.societaDescrizione} (${record.societaCodice})'),
                          _buildDetailRow('Trasferta', record.numeroTrasferta),
                          _buildDetailRow('Data', record.data),
                          if (record.progressivoGiustificativo != null && record.progressivoGiustificativo!.isNotEmpty)
                            _buildDetailRow('Progressivo Giustificativo', record.progressivoGiustificativo!),
                        ]),
                        const SizedBox(height: 24),
                        _buildDetailSection('Spesa ed Economia', Icons.payments_outlined, Colors.green.shade700, [
                          _buildDetailRow('Tipo Spesa', '${record.tipoSpesaDescrizione} (${record.tipoSpesaCodice})'),
                          _buildDetailRow('Importo', '${record.importo.toStringAsFixed(2)} ${record.valuta}', isHighlight: true, highlightColor: Colors.green.shade700),
                          _buildDetailRow('Stato SAP', record.codiceStato ?? '-'),
                          _buildDetailRow('Richiesta CD', record.cdRichiesta ?? '-'),
                          _buildDetailRow('Codice FI', record.fi ?? '-'),
                        ]),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: () => Navigator.pop(context),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green.shade800,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          ),
                          child: const Text('CHIUDI', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _normalizeDate(String dateStr) {
    if (dateStr.trim().isEmpty) return '';
    final d = dateStr.trim();
    try {
      final slashMatch = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{2,4})').firstMatch(d);
      if (slashMatch != null) {
        final day = slashMatch.group(1)!.padLeft(2, '0');
        final month = slashMatch.group(2)!.padLeft(2, '0');
        var year = slashMatch.group(3)!;
        if (year.length == 2) {
          year = "20$year";
        }
        return "$day/$month/$year";
      }

      final dt = DateTime.tryParse(d);
      if (dt != null) {
        return DateFormat('dd/MM/yyyy').format(dt);
      }
      
      if (d.length == 8 && RegExp(r'^\d{8}$').hasMatch(d)) {
        return "${d.substring(6, 8)}/${d.substring(4, 6)}/${d.substring(0, 4)}";
      }

      return d;
    } catch (_) {
      return d;
    }
  }

  Future<void> _exportToExcel(
    List<String> trasferte,
    Map<String, List<EstrattoConto>> groupedRecords,
    List<TracciatoSap> allSapRecords,
    List<EstrattoAmex> allAmexRecords,
    List<TracciatoContabile> allContabileRecords,
    Map<String, String> anagraficaMap,
    Map<String, LogHistory> logHistoryMap,
    List<EstrattoConto> rawRecords, {
    bool isOspitiFilter = false,
    bool isTopFilter = false,
  }) async {
    try {
      final excel = Excel.createExcel();
      final sheet = excel['ControlliEstrattiConto'];
      excel.delete('Sheet1');

      // STILI (Identici a Controlli Trasferte)
      final headerStyle = CellStyle(
        backgroundColorHex: ExcelColor.fromHexString('#003399'), // TIM Blue
        fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
        bold: true,
        horizontalAlign: HorizontalAlign.Center,
        verticalAlign: VerticalAlign.Center,
      );

      final tripHeaderStyle = CellStyle(
        backgroundColorHex: ExcelColor.fromHexString('#F0F2F5'),
        bold: true,
      );

      final ecStyle = CellStyle(fontColorHex: ExcelColor.fromHexString('#6B21A8')); // Purple
      final sapStyle = CellStyle(fontColorHex: ExcelColor.fromHexString('#15803D')); // Green
      final amexStyle = CellStyle(fontColorHex: ExcelColor.fromHexString('#C2410C')); // Orange
      final tracciatoStyle = CellStyle(fontColorHex: ExcelColor.fromHexString('#003399')); // Blue

      // Header principale
      final headers = [
        'TIPO RIGA', 'TRASFERTA', 'CID / PASSEGGERO', 'BOLLA', 
        'DATA INIZIO / DATA', 'DATA FINE',
        'LOCALITÀ / ITINERARIO', 'GIUSTIFICATIVO / SERVIZIO', 
        'SOCIETÀ', 'DATA BOLLA/SPESA', 'IMPORTO €', 'DISC. SAP €', 'DISC. AMEX €', 'DISC. TRACCIATO €',
        'DISC. SAP (SI/NO)', 'DISC. AMEX (SI/NO)', 'DISC. TRACCIATO (SI/NO)'
      ];
      
      for (var i = 0; i < headers.length; i++) {
        var cell = sheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0));
        cell.value = TextCellValue(headers[i]);
        cell.cellStyle = headerStyle;
      }
      sheet.setRowHeight(0, 30);

      // Pre-indicizzazione O(1) per lookup veloce
      final Map<String, List<TracciatoSap>> sapMap = {};
      if (!isOspitiFilter) {
        for (final s in allSapRecords) {
          final key = _cleanT(s.numeroTrasferta);
          if (key.isNotEmpty && _isValidTrasferta(s.numeroTrasferta)) {
            sapMap.putIfAbsent(key, () => []).add(s);
          }
        }
      }

      final Map<String, List<EstrattoAmex>> amexMap = {};
      if (!isOspitiFilter) {
        for (final a in allAmexRecords) {
          final key = a.numeroTrasferta?.trim() ?? '';
          if (key.isNotEmpty && _isValidTrasferta(key)) {
            amexMap.putIfAbsent(key, () => []).add(a);
          }
        }
      }

      final Map<String, List<TracciatoContabile>> contabileMap = {};
      if (!isOspitiFilter) {
        for (final c in allContabileRecords) {
          if (!c.isScarto) {
            final key = c.numeroTrasferta.trim();
            if (key.isNotEmpty && _isValidTrasferta(key)) {
              contabileMap.putIfAbsent(key, () => []).add(c);
            }
          }
        }
      }

      int currentRow = 1;
      for (final t in trasferte) {
        final records = groupedRecords[t] ?? [];
        final isValidT = _isValidTrasferta(t);
        final sapForT = (isValidT && !isOspitiFilter) ? (sapMap[_cleanT(t)] ?? const []) : const <TracciatoSap>[];
        final amexForT = (isValidT && !isOspitiFilter) ? (amexMap[t] ?? const []) : const <EstrattoAmex>[];
        final contabileForT = (isValidT && !isOspitiFilter) ? (contabileMap[t] ?? const []) : const <TracciatoContabile>[];

        final firstEc = records.isNotEmpty ? records.first : null;
        final cid = firstEc?.cid ?? (isOspitiFilter ? '' : (sapForT.isNotEmpty ? sapForT.first.cid : (contabileForT.isNotEmpty ? contabileForT.first.cid : '')));
        final dataInizio = firstEc?.dataIn ?? (isOspitiFilter ? '' : (contabileForT.isNotEmpty ? contabileForT.first.dataInizio : (sapForT.isNotEmpty ? sapForT.first.data : '')));
        final dataFine = firstEc?.dataOut ?? (isOspitiFilter ? '' : (contabileForT.isNotEmpty ? contabileForT.first.dataFine : (sapForT.isNotEmpty ? sapForT.first.data : '')));
        final societa = firstEc?.ragioneSociale ?? (isOspitiFilter ? '' : (sapForT.isNotEmpty ? sapForT.first.societaDescrizione : (contabileForT.isNotEmpty ? contabileForT.first.societa : '')));

        final double totEC = records.fold<double>(0, (sum, ec) => sum + ec.totaleServizio);
        final double totSap = sapForT.fold<double>(0, (sum, sap) => sum + sap.importo);
        final double totAmex = amexForT.fold<double>(0, (sum, ame) => sum + (ame.importoLordo ?? 0));
        final double totTracciato = contabileForT.fold<double>(0, (sum, r) => sum + (r.isNegative ? -r.importo : r.importo));

        final diffSap = isOspitiFilter ? 0.0 : (totEC - totSap);
        final diffAmex = isOspitiFilter ? 0.0 : (totEC - totAmex);
        final diffTracciato = isOspitiFilter ? 0.0 : (totEC - totTracciato);

        final isMatchingSap = isOspitiFilter || sapForT.isEmpty || diffSap.abs() < 0.01;
        final isMatchingAmex = isOspitiFilter || amexForT.isEmpty || diffAmex.abs() < 0.01;
        final isMatchingTracciato = isOspitiFilter || contabileForT.isEmpty || diffTracciato.abs() < 0.01;

        final statusStr = isOspitiFilter
            ? 'FILE OSPITI'
            : 'SAP: ${sapForT.isEmpty ? "-" : (isMatchingSap ? "OK" : "KO")} | AMEX: ${amexForT.isEmpty ? "-" : (isMatchingAmex ? "OK" : "KO")}${contabileForT.isNotEmpty ? " | TRACC.: ${isMatchingTracciato ? 'OK' : 'KO'}" : ""}';

        // RIGA TRASFERTA (RIEPILOGO)
        final tripHeaderRow = [
          'TRASFERTA', t, 'CID: ${_formatCidWithName(cid, anagraficaMap)}', '', 
          _normalizeDate(dataInizio), _normalizeDate(dataFine),
          statusStr, '', societa, '', totEC, diffSap, diffAmex, diffTracciato,
          isMatchingSap ? 'NO' : 'SI',
          isMatchingAmex ? 'NO' : 'SI',
          isMatchingTracciato ? 'NO' : 'SI',
        ];

        for (var i = 0; i < tripHeaderRow.length; i++) {
          var cell = sheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: currentRow));
          final val = tripHeaderRow[i];
          if (val is double) {
            cell.value = DoubleCellValue(val);
          } else {
            cell.value = TextCellValue(val.toString());
          }
          cell.cellStyle = tripHeaderStyle;
        }
        currentRow++;

        // RIGHE ESTRATTO CONTO
        for (final ec in records) {
          final rowData = [
            '  > E. CONTO', '', ec.nomePasseggero.isNotEmpty ? ec.nomePasseggero : ec.cid, ec.bolla, 
            _normalizeDate(ec.dataIn), _normalizeDate(ec.dataOut), ec.itinerario, 
            ec.descrizioneServizio, ec.ragioneSociale, _normalizeDate(ec.dataBolla), ec.totaleServizio, '', '', '', '', '', ''
          ];
          for (var i = 0; i < rowData.length; i++) {
            var cell = sheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: currentRow));
            final val = rowData[i];
            if (val is double) {
              cell.value = DoubleCellValue(val);
            } else {
              cell.value = TextCellValue(val.toString());
            }
            cell.cellStyle = ecStyle;
          }
          currentRow++;
        }

        // RIGHE SAP
        if (!isOspitiFilter) {
          for (final sap in sapForT) {
            final sapName = anagraficaMap[sap.cid.trim()] ??
                anagraficaMap[sap.cid.trim().padLeft(8, '0')] ??
                anagraficaMap[sap.cid.trim().replaceFirst(RegExp(r'^0+'), '')] ??
                sap.nomeDipendente.trim();
            final rowData = [
              '  > SAP', '', sapName.isNotEmpty ? '${sap.cid} - $sapName' : sap.cid, sap.cdRichiesta ?? '', 
              _normalizeDate(sap.data), '', sap.tipoSpesaDescrizione, 
              sap.tipoSpesaCodice, sap.societaDescrizione, _normalizeDate(sap.data), sap.importo, '', '', '', '', '', ''
            ];
            for (var i = 0; i < rowData.length; i++) {
              var cell = sheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: currentRow));
              final val = rowData[i];
              if (val is double) {
                cell.value = DoubleCellValue(val);
              } else {
                cell.value = TextCellValue(val.toString());
              }
              cell.cellStyle = sapStyle;
            }
            currentRow++;
          }
        }

        // RIGHE AMEX
        if (!isOspitiFilter) {
          for (final ame in amexForT) {
            final rowData = [
              '  > AMEX', '', ame.cid ?? '', ame.bolla ?? '', 
              _normalizeDate(ame.dataTransazione ?? ''), '', ame.nomeEsercizio ?? ame.nomeFornitore ?? 'Esercizio AMEX', 
              'AMEX Transaction', '', _normalizeDate(ame.dataTransazione ?? ''), ame.importoLordo ?? 0, '', '', '', '', '', ''
            ];
            for (var i = 0; i < rowData.length; i++) {
              var cell = sheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: currentRow));
              final val = rowData[i];
              if (val is double) {
                cell.value = DoubleCellValue(val);
              } else {
                cell.value = TextCellValue(val.toString());
              }
              cell.cellStyle = amexStyle;
            }
            currentRow++;
          }
        }

        // RIGHE TRACCIATO CONTABILE (se presenti)
        if (!isOspitiFilter) {
          for (final r in contabileForT) {
            final rowData = [
              '  > TRACCIATO', '', r.cid, r.numeroBolla, 
              _normalizeDate(r.dataInizio), _normalizeDate(r.dataFine), r.localita, 
              r.giustificativoSpesa, r.societa, _normalizeDate(r.dataSpesa), r.isNegative ? -r.importo : r.importo, '', '', '', '', '', ''
            ];
            for (var i = 0; i < rowData.length; i++) {
              var cell = sheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: currentRow));
              final val = rowData[i];
              if (val is double) {
                cell.value = DoubleCellValue(val);
              } else {
                cell.value = TextCellValue(val.toString());
              }
              cell.cellStyle = tracciatoStyle;
            }
            currentRow++;
          }
        }

        currentRow++; // Riga vuota separatrice
      }

      // Larghezze colonne
      sheet.setColumnWidth(0, 15);
      sheet.setColumnWidth(1, 15);
      sheet.setColumnWidth(2, 25);
      sheet.setColumnWidth(3, 15);
      sheet.setColumnWidth(4, 20);
      sheet.setColumnWidth(5, 20);
      sheet.setColumnWidth(6, 40);
      sheet.setColumnWidth(7, 30);
      sheet.setColumnWidth(8, 25);
      sheet.setColumnWidth(9, 15);
      sheet.setColumnWidth(10, 15);
      sheet.setColumnWidth(11, 15);
      sheet.setColumnWidth(12, 15);
      sheet.setColumnWidth(13, 15);
      sheet.setColumnWidth(14, 20);
      sheet.setColumnWidth(15, 20);
      sheet.setColumnWidth(16, 20);

      // FOGLIO 2: DETTAGLIO FLAT (RIGA PER RIGA)
      final detailSheet = excel['DettaglioFlat'];
      final detailHeaders = [
        'TRASFERTA', 'FONTE', 'CID', 'PASSEGGERO / DETTAGLIO', 'BOLLA', 
        'DATA', 'LOCALITÀ / DESCRIZIONE', 'GIUSTIFICATIVO / SERVIZIO', 
        'IMPORTO €', 'SOCIETÀ', 'FILE SORGENTE'
      ];

      for (var i = 0; i < detailHeaders.length; i++) {
        var cell = detailSheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0));
        cell.value = TextCellValue(detailHeaders[i]);
        cell.cellStyle = headerStyle;
      }
      detailSheet.setRowHeight(0, 30);

      int dRow = 1;
      for (final t in trasferte) {
        // Records EC
        for (final ec in groupedRecords[t] ?? []) {
          final ecName = ec.nomePasseggero.trim().isNotEmpty
              ? ec.nomePasseggero.trim()
              : (anagraficaMap[ec.cid.trim()] ??
                  anagraficaMap[ec.cid.trim().padLeft(8, '0')] ??
                  anagraficaMap[ec.cid.trim().replaceFirst(RegExp(r'^0+'), '')] ??
                  '');
          final rowData = [
            t, 'E. CONTO', ec.cid, ecName, ec.bolla, 
            _normalizeDate(ec.dataBolla), ec.itinerario, ec.descrizioneServizio, 
            ec.totaleServizio, ec.ragioneSociale, logHistoryMap[ec.logHistoryId]?.fileName ?? ec.logHistoryId ?? '-'
          ];
          for (var i = 0; i < rowData.length; i++) {
            var cell = detailSheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: dRow));
            final val = rowData[i];
            if (val is double) {
              cell.value = DoubleCellValue(val);
            } else {
              cell.value = TextCellValue(val.toString());
            }
          }
          dRow++;
        }

        // Records SAP
        if (!isOspitiFilter) {
          for (final sap in sapMap[_cleanT(t)] ?? const []) {
            final sapName = anagraficaMap[sap.cid.trim()] ??
                anagraficaMap[sap.cid.trim().padLeft(8, '0')] ??
                anagraficaMap[sap.cid.trim().replaceFirst(RegExp(r'^0+'), '')] ??
                sap.nomeDipendente.trim();
            final rowData = [
              t, 'SAP', sap.cid, sapName, sap.cdRichiesta ?? '', 
              _normalizeDate(sap.data), sap.tipoSpesaDescrizione, sap.tipoSpesaCodice, 
              sap.importo, sap.societaDescrizione, '-'
            ];
            for (var i = 0; i < rowData.length; i++) {
              var cell = detailSheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: dRow));
              final val = rowData[i];
              if (val is double) {
                cell.value = DoubleCellValue(val);
              } else {
                cell.value = TextCellValue(val.toString());
              }
            }
            dRow++;
          }
        }

        // Records AMEX
        if (!isOspitiFilter) {
          for (final ame in amexMap[t] ?? const []) {
            final rowData = [
              t, 'AMEX', ame.cid ?? '', ame.nomeViaggiatore ?? '', ame.bolla ?? '', 
              _normalizeDate(ame.dataTransazione ?? ''), ame.nomeEsercizio ?? ame.nomeFornitore ?? '', 'AMEX', 
              ame.importoLordo ?? 0, '', '-'
            ];
            for (var i = 0; i < rowData.length; i++) {
              var cell = detailSheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: dRow));
              final val = rowData[i];
              if (val is double) {
                cell.value = DoubleCellValue(val);
              } else {
                cell.value = TextCellValue(val.toString());
              }
            }
            dRow++;
          }
        }

        // Records Tracciato
        if (!isOspitiFilter) {
          for (final r in contabileMap[t] ?? const []) {
            final rowData = [
              t, 'TRACCIATO', r.cid, '', r.numeroBolla, 
              _normalizeDate(r.dataSpesa), r.localita, 
              r.giustificativoSpesa, r.isNegative ? -r.importo : r.importo, r.societa, '-'
            ];
            for (var i = 0; i < rowData.length; i++) {
              var cell = detailSheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: dRow));
              final val = rowData[i];
              if (val is double) {
                cell.value = DoubleCellValue(val);
              } else {
                cell.value = TextCellValue(val.toString());
              }
            }
            dRow++;
          }
        }
      }

      detailSheet.setColumnWidth(0, 15);
      detailSheet.setColumnWidth(1, 15);
      detailSheet.setColumnWidth(2, 15);
      detailSheet.setColumnWidth(3, 25);
      detailSheet.setColumnWidth(4, 15);
      detailSheet.setColumnWidth(5, 15);
      detailSheet.setColumnWidth(6, 40);
      detailSheet.setColumnWidth(7, 30);
      detailSheet.setColumnWidth(8, 15);
      detailSheet.setColumnWidth(9, 25);
      detailSheet.setColumnWidth(10, 25);

      // FOGLIO 3: DATI ORIGINALI ESTRATTO CONTO
      final rawSheet = excel['DatiCompletiEC'];
      final rawHeaders = [
        'ID', 'Nr Estratto Conto', 'Nr Bolla', 'Bolla Calcolata', 'Data Bolla', 'Data Competenza',
        'Codice Cliente', 'Ragione Sociale', 'Tipo Transazione', 'Tipo Servizio', 'Descrizione Servizio',
        'Itinerario', 'Fornitore', 'Codice Viaggio', 'Nr Pax', 'Nr Tkt Bolla', 'Nome Passeggero',
        'Met Pagamento Serv', 'Met Pagamento Fee', 'Importo Servizio', 'Tasse', 'Fee', 'Codice Iva',
        'Iva Servizio', 'Iva Tasse', 'Iva Fee', 'Totale Servizio', 'Totale Tasse', 'Totale Servizio Generale',
        'Totale Fee', 'Data In', 'Data Out', 'Località Partenza', 'Località Arrivo', 'Codice Trattamento',
        'Codice Sistemazione', 'Richiedente', 'CID', 'Nominativo', 'Centro Costo', 'Numero Trasferta',
        'Campo Statistico 4', 'Riga CRM', 'SAP NO SAP', 'Campo Statistico 7', 'Campo Statistico 8',
        'Campo Statistico 9', 'Campo Statistico 10', 'Numero CC Servizio', 'Numero CC Fee',
        'Numero Docum Servizio', 'Numero Docum Fee', 'Nr Notti', 'Segue Fattura Servizi',
        'Servizio Da Pagare', 'Merchant Fee', 'Descrizione Spedire A', 'Descrizione Righe Pratiche',
        'Riga File Originale', 'File Sorgente'
      ];
      for (var i = 0; i < rawHeaders.length; i++) {
        var cell = rawSheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0));
        cell.value = TextCellValue(rawHeaders[i]);
        cell.cellStyle = headerStyle;
      }
      rawSheet.setRowHeight(0, 30);

      int rRow = 1;
      for (final r in rawRecords) {
        final rowVals = [
          IntCellValue(r.id),
          TextCellValue(r.nrEstrattoConto),
          TextCellValue(r.nrBolla),
          TextCellValue(r.bolla),
          TextCellValue(r.dataBolla),
          TextCellValue(r.dataCompetenza),
          TextCellValue(r.codiceCliente),
          TextCellValue(r.ragioneSociale),
          TextCellValue(r.tipoTransazione),
          TextCellValue(r.tipoServizio),
          TextCellValue(r.descrizioneServizio),
          TextCellValue(r.itinerario),
          TextCellValue(r.fornitore),
          TextCellValue(r.codiceViaggio),
          TextCellValue(r.nrPax),
          TextCellValue(r.nrTktBolla),
          TextCellValue(r.nomePasseggero),
          TextCellValue(r.metPagamentoServ),
          TextCellValue(r.metPagamentoFee),
          DoubleCellValue(r.importoServizio),
          DoubleCellValue(r.tasse),
          DoubleCellValue(r.fee),
          TextCellValue(r.codiceIva),
          DoubleCellValue(r.importoIvaServizio),
          DoubleCellValue(r.importoIvaTasse),
          DoubleCellValue(r.importoIvaFee),
          DoubleCellValue(r.totaleServizio),
          DoubleCellValue(r.totaleTasse),
          DoubleCellValue(r.totaleServizioGenerale),
          DoubleCellValue(r.totaleFee),
          TextCellValue(r.dataIn),
          TextCellValue(r.dataOut),
          TextCellValue(r.localitaPartenza),
          TextCellValue(r.localitaArrivo),
          TextCellValue(r.codiceTrattamento),
          TextCellValue(r.codiceSistemazione),
          TextCellValue(r.richiedente),
          TextCellValue(r.cid),
          TextCellValue(anagraficaMap[r.cid.trim()] ?? ''),
          TextCellValue(r.centroCosto),
          TextCellValue(r.numeroTrasferta),
          TextCellValue(r.campoStatistico4),
          TextCellValue(r.rigaCrm),
          TextCellValue(r.sapNoSap),
          TextCellValue(r.campoStatistico7),
          TextCellValue(r.campoStatistico8),
          TextCellValue(r.campoStatistico9),
          TextCellValue(r.campoStatistico10),
          TextCellValue(r.numeroCCServizio),
          TextCellValue(r.numeroCCFee),
          TextCellValue(r.numeroDocumServizio),
          TextCellValue(r.numeroDocumFee),
          TextCellValue(r.nrNotti),
          TextCellValue(r.segueFatturaServizi),
          TextCellValue(r.servizioDaPagare),
          DoubleCellValue(r.merchantFee),
          TextCellValue(r.descrizioneSpedireA),
          TextCellValue(r.descrizioneRighePratiche),
          IntCellValue(r.sourceFileLine ?? 0),
          TextCellValue(logHistoryMap[r.logHistoryId]?.fileName ?? r.logHistoryId ?? '-'),
        ];
        for (var i = 0; i < rowVals.length; i++) {
          var cell = rawSheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: rRow));
          cell.value = rowVals[i];
        }
        rRow++;
      }

      final fileBytes = excel.encode();
      if (fileBytes == null) return;

      String exportSuffix = '';
      if (isOspitiFilter && isTopFilter) {
        exportSuffix = '_OSPITI_TOP';
      } else if (isOspitiFilter) {
        exportSuffix = '_OSPITI';
      } else if (isTopFilter) {
        exportSuffix = '_TOP';
      }

      String dialogTitle = 'Salva Export Estratti Conto';
      if (isOspitiFilter && isTopFilter) {
        dialogTitle = 'Salva Export Estratti Conto (File OSPITI + TOP)';
      } else if (isOspitiFilter) {
        dialogTitle = 'Salva Export Estratti Conto (File OSPITI)';
      } else if (isTopFilter) {
        dialogTitle = 'Salva Export Estratti Conto (File TOP)';
      }

      final outputFile = await FilePicker.saveFile(
        dialogTitle: dialogTitle,
        fileName: 'SkyAudit_EstrattiConto${exportSuffix}_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.xlsx',
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
      );

      if (outputFile != null) {
        final file = File(outputFile);
        await file.writeAsBytes(fileBytes);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Export completato con successo'), backgroundColor: Colors.green),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Errore durante l\'export: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }
}
