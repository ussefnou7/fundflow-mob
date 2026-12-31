import 'dart:typed_data';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_error.dart';
import '../domain/work_order_models.dart';

/// «أوامر العمل» on the server. Every call carries the active company; the server
/// decides what the viewer may read and do (docs/work-orders.md §5).
class WorkOrdersRepository {
  const WorkOrdersRepository(this._client);
  final ApiClient _client;

  /// A page of the company's orders the viewer may see; [status] is a status code or empty.
  Future<WorkOrderPage> list({
    String search = '',
    String status = '',
    int page = 0,
    int size = 20,
  }) async {
    final query = Uri(
      queryParameters: {
        'page': '$page',
        'size': '$size',
        if (search.trim().isNotEmpty) 'search': search.trim(),
        if (status.isNotEmpty) 'status': status,
      },
    ).query;
    return WorkOrderPage.fromJson(
      requireMap(await _client.get('/work-orders?$query')),
    );
  }

  /// One order with its phases; another manager's order answers 404.
  Future<WorkOrder> order(String id) async =>
      WorkOrder.fromJson(requireMap(await _client.get('/work-orders/$id')));

  /// «المراحل»: the viewer's phases not yet accepted, nearest due day first.
  Future<List<MyPhase>> myPhases() async => requireList(
    await _client.get('/work-orders/my-phases'),
  ).whereType<Map>().map(MyPhase.fromJson).toList(growable: false);

  /// The members who may manage an order or take a phase.
  Future<List<WorkOrderPerson>> people() async => requireList(
    await _client.get('/work-orders/people'),
  ).whereType<Map>().map(WorkOrderPerson.fromJson).toList(growable: false);

  /// The project centres (and their contracts) an order may link to.
  Future<WorkOrderLinkOptions> linkOptions() async =>
      WorkOrderLinkOptions.fromJson(
        requireMap(await _client.get('/work-orders/link-options')),
      );

  /// The company's phase templates; the form offers the active ones.
  Future<List<PhaseTemplate>> templates() async => requireList(
    await _client.get('/work-order-templates'),
  ).whereType<Map>().map(PhaseTemplate.fromJson).toList(growable: false);

  /// Creates an order, with the template's phases when one is chosen.
  Future<WorkOrder> create(WorkOrderInput input) async => WorkOrder.fromJson(
    requireMap(
      await _client.postJson('/work-orders', {
        ...input.toJson(),
        'templateId': input.templateId,
      }),
    ),
  );

  /// Replaces the order's header.
  Future<WorkOrder> update(WorkOrder order, WorkOrderInput input) async =>
      WorkOrder.fromJson(
        requireMap(
          await _client.putJson('/work-orders/${order.id}', {
            ...input.toJson(),
            'version': order.version,
          }),
        ),
      );

  /// Adds a phase at the end of the order.
  Future<void> addPhase(WorkOrder order, PhaseInput input) async => requireMap(
    await _client.postJson('/work-orders/${order.id}/phases', {
      ...input.toJson(),
      'orderVersion': order.version,
    }),
  );

  /// Edits a phase not yet accepted.
  Future<void> updatePhase(WorkOrderPhase phase, PhaseInput input) async =>
      requireMap(
        await _client.putJson('/work-order-phases/${phase.id}', {
          ...input.toJson(),
          'version': phase.version,
        }),
      );

  /// The responsible starts the phase; the earlier phases must all be accepted.
  Future<void> start(WorkOrderPhase phase) async => requireMap(
    await _client.postJson('/work-order-phases/${phase.id}/start', {
      'version': phase.version,
    }),
  );

  /// Delivers by an https [link], or by one image or PDF at [filePath], with an optional note.
  Future<void> deliver(
    WorkOrderPhase phase, {
    String? link,
    String? filePath,
    String? note,
  }) async {
    final delivery = {
      'link': filePath == null ? link : null,
      'note': note,
      'version': phase.version,
    };
    final path = '/work-order-phases/${phase.id}/deliver';
    final response = filePath == null
        ? await _client.postJson(path, delivery)
        : await _client.postMultipart(
            path,
            jsonPartName: 'delivery',
            json: delivery,
            filePartName: 'file',
            filePath: filePath,
          );
    requireMap(response);
  }

  /// The manager accepts a delivered phase; the next phase may then start.
  Future<void> accept(WorkOrderPhase phase) async => requireMap(
    await _client.postJson('/work-order-phases/${phase.id}/accept', {
      'version': phase.version,
    }),
  );

  /// The manager returns a delivered phase for rework, with the reason.
  Future<void> returnForRework(WorkOrderPhase phase, String reason) async =>
      requireMap(
        await _client.postJson('/work-order-phases/${phase.id}/return', {
          'reason': reason.trim(),
          'version': phase.version,
        }),
      );

  /// The bytes of a phase's delivered file, exactly as uploaded.
  Future<Uint8List> deliveryFile(
    WorkOrderPhase phase,
    DeliveryFile file,
  ) async {
    final response = await _client.getBytes(
      '/work-order-phases/${phase.id}/files/${file.id}',
    );
    final data = response.data;
    if (response.statusCode != 200 || data == null) {
      throw ApiError.fromResponse(response);
    }
    return Uint8List.fromList(data);
  }
}
