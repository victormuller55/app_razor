/// Regras de cancelamento, atraso, falta e reembolso que a API aplica.
class PoliticaAgendamentoModel {
  const PoliticaAgendamentoModel({
    this.prazoCancelamentoMinutos = 60,
    this.toleranciaAtrasoMinutos = 15,
    this.multaAutomatica = false,
    this.prazoRemarcacaoFaltaHoras = 24,
    this.retencaoFaltaPercentual = 30,
    this.regras = const <String>[],
    this.presencaRaioMetros = 100,
    this.presencaPrecisaoMaximaMetros = 100,
    this.presencaAntecedenciaMinutos = 60,
  });

  factory PoliticaAgendamentoModel.fromJson(Map<String, dynamic> json) {
    final dynamic regras = json['regras'];
    return PoliticaAgendamentoModel(
      prazoCancelamentoMinutos: _minutos(
        json['prazo_cancelamento_minutos'],
        60,
      ),
      toleranciaAtrasoMinutos: _minutos(json['tolerancia_atraso_minutos'], 15),
      multaAutomatica: json['multa_automatica'] == true,
      prazoRemarcacaoFaltaHoras: _minutos(
        json['prazo_remarcacao_falta_horas'],
        24,
      ),
      retencaoFaltaPercentual: _percentual(
        json['retencao_falta_percentual'],
        30,
      ),
      regras: regras is List
          ? regras
                .whereType<String>()
                .where((String r) => r.trim().isNotEmpty)
                .toList()
          : const <String>[],
      presencaRaioMetros: _minutos(json['presenca_raio_metros'], 100),
      presencaPrecisaoMaximaMetros: _minutos(
        json['presenca_precisao_maxima_metros'],
        100,
      ),
      presencaAntecedenciaMinutos: _minutos(
        json['presenca_antecedencia_minutos'],
        60,
      ),
    );
  }

  /// Valores padrão, usados enquanto a API não responde.
  static const PoliticaAgendamentoModel padrao = PoliticaAgendamentoModel();

  final int prazoCancelamentoMinutos;
  final int toleranciaAtrasoMinutos;
  final bool multaAutomatica;

  /// Depois da falta, quanto tempo o cliente tem para remarcar sem perder nada.
  final int prazoRemarcacaoFaltaHoras;

  /// Falta sem remarcação: parte do valor que fica com a barbearia.
  final int retencaoFaltaPercentual;
  final List<String> regras;

  /// Confirmação de presença pela localização (a API confere de novo): distância máxima da barbearia,
  /// precisão mínima da posição e quanto antes do horário ela abre (fecha no fim da tolerância).
  final int presencaRaioMetros;
  final int presencaPrecisaoMaximaMetros;
  final int presencaAntecedenciaMinutos;

  String get prazoRemarcacaoLabel => prazoRemarcacaoFaltaHoras == 24
      ? '24 horas (1 dia)'
      : duracaoLabel(prazoRemarcacaoFaltaHoras * 60);

  int get devolucaoFaltaPercentual => 100 - retencaoFaltaPercentual;

  String get prazoLabel => duracaoLabel(prazoCancelamentoMinutos);

  String get toleranciaLabel => duracaoLabel(toleranciaAtrasoMinutos);

  /// Regras da API; sem elas, o resumo com os valores conhecidos.
  List<String> get regrasParaExibir {
    if (regras.isNotEmpty) {
      return regras;
    }

    return <String>[
      'Cancele pelo app até $prazoLabel antes do horário para liberar a agenda da barbearia.',
      'Depois desse prazo você ainda pode cancelar, sem multa: o pedido fica registrado como cancelamento fora do prazo e o que você pagou pelo app é devolvido por inteiro.',
      'Tolerância de atraso: $toleranciaLabel. Sem chegada confirmada até lá, o horário é liberado e registrado como falta (não comparecimento).',
      'Se faltar, você tem $prazoRemarcacaoLabel para remarcar o mesmo serviço pelo app, sem perder nada: o valor pago passa para o novo horário.',
      'Se não remarcar nesse prazo e tiver pago pelo app, $retencaoFaltaPercentual% do valor do serviço fica com a barbearia pelo horário reservado e os outros $devolucaoFaltaPercentual% são devolvidos a você pelo Mercado Pago.',
      'O horário remarcado depois de uma falta não pode ser remarcado de novo por esta regra: se você cancelar ou faltar nele, $retencaoFaltaPercentual% do valor fica com a barbearia e o restante é devolvido.',
      'Se você não pagou pelo app, a falta não gera cobrança.',
      'Se a barbearia cancelar, o que você pagou pelo app é devolvido por inteiro.',
      'Essas regras não afastam os direitos garantidos pelo Código de Defesa do Consumidor.',
    ];
  }

  /// O prazo já passou: cancelar ainda é possível, mas fica registrado como fora do prazo.
  /// Exatamente no limite ainda está no prazo, como na API.
  bool foraDoPrazo(DateTime? inicio, DateTime agora) {
    if (inicio == null) {
      return false;
    }

    return agora.isAfter(
      inicio.subtract(Duration(minutes: prazoCancelamentoMinutos)),
    );
  }

  static String duracaoLabel(int minutos) {
    if (minutos % 60 == 0) {
      final int horas = minutos ~/ 60;
      return horas == 1 ? '1 hora' : '$horas horas';
    }

    return '$minutos minutos';
  }

  static int _percentual(dynamic valor, int padrao) {
    if (valor is num && valor >= 0 && valor <= 100) {
      return valor.toInt();
    }

    return padrao;
  }

  static int _minutos(dynamic valor, int padrao) {
    if (valor is num && valor > 0) {
      return valor.toInt();
    }

    return padrao;
  }
}
