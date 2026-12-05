/// O que o formulário do Mercado Pago devolve: um token de uso único no lugar do cartão.
/// Nunca é guardado no aparelho.
class CartaoTokenModel {
  const CartaoTokenModel({
    required this.token,
    required this.metodo,
    this.emissor,
    this.tipoDocumento,
    this.numeroDocumento,
    this.debito = false,
  });

  final String token;
  final String metodo;
  final String? emissor;
  final String? tipoDocumento;
  final String? numeroDocumento;

  /// Escolheu cartão de débito (o banco pode pedir autenticação).
  final bool debito;

  /// Null se a página não mandou o mínimo para cobrar.
  static CartaoTokenModel? daPagina(
    Map<String, dynamic> dados, {
    bool debito = false,
  }) {
    final String? token = _texto(dados['token']);
    final String? metodo = _texto(dados['metodo']);
    if (token == null || metodo == null) {
      return null;
    }
    return CartaoTokenModel(
      token: token,
      metodo: metodo,
      emissor: _texto(dados['emissor']),
      tipoDocumento: _texto(dados['tipo_documento']),
      numeroDocumento: _texto(dados['numero_documento']),
      debito: debito,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'token': token,
    'metodo': metodo,
    if (debito) 'tipo': 'debit_card',
    'emissor': ?emissor,
    'tipo_documento': ?tipoDocumento,
    'numero_documento': ?numeroDocumento,
  };

  static String? _texto(dynamic valor) {
    final String texto = valor?.toString().trim() ?? '';
    return texto.isEmpty ? null : texto;
  }
}
