import 'dart:io';

import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../core/config/app_config.dart';
import '../core/utils/date_helpers.dart';
import '../models/action_item.dart';
import '../models/decision.dart';
import '../models/group.dart';
import '../models/meeting.dart';

/// Builds a shareable, formatted PDF of a meeting's confirmed minutes.
class MinutesPdfService {
  static const PdfColor _indigo = PdfColor.fromInt(0xFF4F46E5);
  static const PdfColor _slate = PdfColor.fromInt(0xFF64748B);
  static const PdfColor _ink = PdfColor.fromInt(0xFF0F172A);
  static const PdfColor _light = PdfColor.fromInt(0xFFF1F5F9);

  Future<File> build({
    required Meeting meeting,
    required Group? group,
    required List<Decision> decisions,
    required List<ActionItem> actionItems,
    required String preparedBy,
  }) async {
    final pw.Document document = pw.Document(
      title: 'Minutes — ${meeting.title}',
      author: AppConfig.appName,
      creator: AppConfig.appName,
    );

    final DateFormat dateFormat = DateFormat('d MMM yyyy, h:mm a');

    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        header: (pw.Context context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: <pw.Widget>[
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: <pw.Widget>[
                pw.Text(
                  AppConfig.appName.toUpperCase(),
                  style: pw.TextStyle(
                    color: _indigo,
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 1.2,
                  ),
                ),
                pw.Text(
                  'Generated ${DateFormat('d MMM yyyy').format(DateTime.now())}',
                  style: const pw.TextStyle(color: _slate, fontSize: 9),
                ),
              ],
            ),
            pw.SizedBox(height: 6),
            pw.Divider(color: PdfColor.fromInt(0xFFE2E8F0)),
          ],
        ),
        footer: (pw.Context context) => pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: <pw.Widget>[
            pw.Text(
              'Prepared by $preparedBy',
              style: const pw.TextStyle(color: _slate, fontSize: 8),
            ),
            pw.Text(
              'Page ${context.pageNumber} of ${context.pagesCount}',
              style: const pw.TextStyle(color: _slate, fontSize: 8),
            ),
          ],
        ),
        build: (pw.Context context) => <pw.Widget>[
          pw.Text(
            meeting.title,
            style: pw.TextStyle(
              fontSize: 22,
              fontWeight: pw.FontWeight.bold,
              color: _ink,
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            group?.name ?? meeting.groupName,
            style: const pw.TextStyle(fontSize: 12, color: _slate),
          ),
          pw.SizedBox(height: 16),
          _metaTable(meeting, dateFormat),
          pw.SizedBox(height: 20),
          _sectionTitle('Meeting summary'),
          pw.Text(
            meeting.summary.trim().isEmpty
                ? 'No summary recorded.'
                : meeting.summary,
            style: const pw.TextStyle(
              fontSize: 10.5,
              lineSpacing: 2,
              color: _ink,
            ),
          ),
          if (meeting.keyPoints.isNotEmpty) ...<pw.Widget>[
            pw.SizedBox(height: 16),
            _sectionTitle('Discussion points'),
            ...meeting.keyPoints.map(
              (String point) => pw.Bullet(
                text: point,
                style: const pw.TextStyle(
                  fontSize: 10,
                  lineSpacing: 2,
                  color: _ink,
                ),
              ),
            ),
          ],
          pw.SizedBox(height: 16),
          _sectionTitle('Decisions'),
          if (decisions.isEmpty)
            pw.Text(
              'No decisions were confirmed.',
              style: const pw.TextStyle(fontSize: 10, color: _slate),
            )
          else
            ...decisions.map(
              (Decision decision) => pw.Bullet(
                text: decision.text,
                style: const pw.TextStyle(
                  fontSize: 10,
                  lineSpacing: 2,
                  color: _ink,
                ),
              ),
            ),
          pw.SizedBox(height: 16),
          _sectionTitle('Action items'),
          if (actionItems.isEmpty)
            pw.Text(
              'No action items were confirmed.',
              style: const pw.TextStyle(fontSize: 10, color: _slate),
            )
          else
            _actionTable(actionItems),
          if (meeting.openQuestions.isNotEmpty) ...<pw.Widget>[
            pw.SizedBox(height: 16),
            _sectionTitle('Open questions'),
            ...meeting.openQuestions.map(
              (String question) => pw.Bullet(
                text: question,
                style: const pw.TextStyle(
                  fontSize: 10,
                  lineSpacing: 2,
                  color: _ink,
                ),
              ),
            ),
          ],
          pw.SizedBox(height: 24),
          pw.Text(
            'Confirmed minutes generated with ${AppConfig.appName}. '
            'AI suggestions were reviewed and approved by the attendees.',
            style: const pw.TextStyle(fontSize: 8.5, color: _slate),
          ),
        ],
      ),
    );

    final Directory dir = await getTemporaryDirectory();
    final String safeTitle = meeting.title
        .replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '')
        .trim();
    final File file = File(
      '${dir.path}/Minutes_${safeTitle.isEmpty ? 'meeting' : safeTitle}_${AppDate.isoDay(meeting.scheduledAt)}.pdf',
    );
    await file.writeAsBytes(await document.save());
    return file;
  }

  Future<void> share(File file) => Printing.sharePdf(
    bytes: file.readAsBytesSync(),
    filename: file.uri.pathSegments.last,
  );

  Future<void> print(File file) =>
      Printing.layoutPdf(onLayout: (PdfPageFormat _) => file.readAsBytes());

  pw.Widget _metaTable(Meeting meeting, DateFormat dateFormat) {
    final List<List<String>> rows = <List<String>>[
      <String>['Date', dateFormat.format(meeting.scheduledAt.toLocal())],
      <String>['Duration', meeting.durationLabel],
      <String>[
        'Organiser',
        meeting.createdByName.isEmpty ? '—' : meeting.createdByName,
      ],
      <String>[
        'Participants',
        meeting.participants.isEmpty
            ? '—'
            : meeting.participants
                  .map((MeetingParticipant p) => p.name)
                  .join(', '),
      ],
      <String>[
        'Minutes confirmed',
        meeting.confirmedAt == null
            ? 'Yes'
            : dateFormat.format(meeting.confirmedAt!.toLocal()),
      ],
    ];
    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: _light,
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Column(
        children: rows
            .map(
              (List<String> row) => pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: <pw.Widget>[
                    pw.SizedBox(
                      width: 110,
                      child: pw.Text(
                        row[0].toUpperCase(),
                        style: pw.TextStyle(
                          fontSize: 8,
                          color: _slate,
                          fontWeight: pw.FontWeight.bold,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    pw.Expanded(
                      child: pw.Text(
                        row[1],
                        style: const pw.TextStyle(fontSize: 9.5, color: _ink),
                      ),
                    ),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  pw.Widget _sectionTitle(String title) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 6),
    child: pw.Text(
      title.toUpperCase(),
      style: pw.TextStyle(
        fontSize: 10,
        fontWeight: pw.FontWeight.bold,
        color: _indigo,
        letterSpacing: 0.8,
      ),
    ),
  );

  pw.Widget _actionTable(List<ActionItem> items) {
    return pw.TableHelper.fromTextArray(
      headers: <String>['Task', 'Owner', 'Deadline', 'Status'],
      headerStyle: pw.TextStyle(
        fontSize: 8.5,
        fontWeight: pw.FontWeight.bold,
        color: _indigo,
      ),
      headerDecoration: const pw.BoxDecoration(color: _light),
      cellStyle: const pw.TextStyle(fontSize: 9, color: _ink),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 7),
      columnWidths: <int, pw.TableColumnWidth>{
        0: pw.FlexColumnWidth(4),
        1: pw.FlexColumnWidth(2),
        2: pw.FlexColumnWidth(2),
        3: pw.FlexColumnWidth(1.4),
      },
      data: items
          .map(
            (ActionItem item) => <String>[
              item.description,
              item.ownerLabel,
              item.dueDate == null
                  ? 'Unspecified'
                  : AppDate.dayMonthYear(item.dueDate),
              item.status.label,
            ],
          )
          .toList(),
    );
  }
}
