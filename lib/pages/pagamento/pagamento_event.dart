abstract class PagamentoEvent {}

/// Gera (ou retoma) o Pix do agendamento.
class PagamentoIniciarEvent extends PagamentoEvent {}

/// O app voltou para a frente (ex.: depois de pagar no app do banco): confere com a API.
class PagamentoRetornouEvent extends PagamentoEvent {}

/// Confere o estado de novo (automático enquanto o Pix está aberto, ou pelo botão).
class PagamentoConsultarEvent extends PagamentoEvent {}

/// O cliente terminou a autenticação no banco: espera o resultado pela API.
class PagamentoAutenticadoEvent extends PagamentoEvent {}

/// Paga o Pix de teste pela API local (botão que só aparece com `pixDeTeste`).
class PagamentoSimularEvent extends PagamentoEvent {}
