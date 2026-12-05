import 'dart:convert';

import 'package:app_razor/app_config/const/app_endpoints.dart';
import 'package:app_razor/functions/http_cache.dart';
import 'package:app_razor/models/cartao_salvo_model.dart';
import 'package:app_razor/pages/pagamento/pagamento_service.dart';
import 'package:muller_package/muller_package.dart';

/// Se a API permite cadastrar cartões. Na dúvida (sem rede, API antiga), não.
Future<bool> cadastroDeCartaoDisponivel() async {
  try {
    final dynamic json = jsonDecode((await consultarOpcoesPagamento()).body);
    return json is Map<String, dynamic> && json['cartao_salvo'] == true;
  } catch (_) {
    return false;
  }
}

/// Nunca vem do cache: cartão removido não pode reaparecer.
Future<List<CartaoSalvoModel>> listarCartoes() async {
  final AppResponse response = await HttpCache.getHTTPCached(
    endpoint: AppEndpoints.endpointCartoes,
    forceRefresh: true,
  );
  return (jsonDecode(response.body) as List<dynamic>)
      .map((dynamic c) => CartaoSalvoModel.fromJson(c as Map<String, dynamic>))
      .toList();
}

Future<void> cadastrarCartao(String token) async {
  await HttpCache.postHTTPCached(
    endpoint: AppEndpoints.endpointCartoes,
    body: <String, dynamic>{'token': token},
  );
}

Future<void> removerCartao(int id) async {
  await HttpCache.deleteHTTPCached(endpoint: AppEndpoints.endpointCartao(id));
}
