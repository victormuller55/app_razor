/// Cartão de crédito cadastrado no perfil. Só o que identifica: o cartão fica no Mercado Pago.
class CartaoSalvoModel {
  const CartaoSalvoModel({
    required this.id,
    required this.referencia,
    required this.metodo,
    required this.ultimosDigitos,
    required this.mesValidade,
    required this.anoValidade,
    this.emissor,
    this.tamanhoCvv = 3,
    this.vencido = false,
  });

  final int id;

  /// Id do cartão no Mercado Pago, usado pelo formulário junto com o CVV.
  final String referencia;
  final String metodo;
  final String? emissor;
  final String ultimosDigitos;
  final int mesValidade;
  final int anoValidade;
  final int tamanhoCvv;
  final bool vencido;

  factory CartaoSalvoModel.fromJson(Map<String, dynamic> json) =>
      CartaoSalvoModel(
        id: (json['id'] as num).toInt(),
        referencia: json['referencia'].toString(),
        metodo: json['metodo']?.toString() ?? '',
        emissor: json['emissor']?.toString(),
        ultimosDigitos: json['ultimos_digitos']?.toString() ?? '',
        mesValidade: (json['mes_validade'] as num?)?.toInt() ?? 0,
        anoValidade: (json['ano_validade'] as num?)?.toInt() ?? 0,
        tamanhoCvv: (json['tamanho_cvv'] as num?)?.toInt() ?? 3,
        vencido: json['vencido'] == true,
      );

  String get bandeira => switch (metodo) {
    'visa' => 'Visa',
    'master' => 'Mastercard',
    'elo' => 'Elo',
    'amex' => 'American Express',
    'hipercard' => 'Hipercard',
    _ => 'Cartão',
  };

  String get validade =>
      '${mesValidade.toString().padLeft(2, '0')}/${(anoValidade % 100).toString().padLeft(2, '0')}';

  /// O que a página do formulário precisa para pagar com este cartão.
  Map<String, dynamic> paraFormulario() => <String, dynamic>{
    'referencia': referencia,
    'nome': bandeira,
    'final': ultimosDigitos,
    'metodo': metodo,
    'emissor': emissor,
    'cvv': tamanhoCvv,
  };
}
