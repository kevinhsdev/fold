// =====================================================================
// bancos.dart: a cara de cada cartão. Cor, marca e bandeira.
// As marcas pertencem aos seus donos e só identificam o cartão da pessoa.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'componentes.dart';
import 'planejamento.dart';
import 'tema.dart';
import 'transacao.dart';

class AvisoDasMarcas extends StatelessWidget {
  const AvisoDasMarcas({super.key});

  @override
  Widget build(BuildContext context) => Text(
    'As marcas dos bancos e das bandeiras são dos donos delas e só servem para você achar o seu cartão. O Fold não é de nenhum banco nem tem vínculo com eles.',
    textAlign: TextAlign.center,
    style: letra(context, 13, peso: 500, suave: true).copyWith(height: 1.45),
  );
}

// [claro] fica no alto à direita e [escuro] embaixo à esquerda, onde o texto
// passa. [bandeira] é só a sugestão inicial: a pessoa troca.
typedef Banco = ({
  String nome,
  Color claro,
  Color escuro,
  Color tinta,
  String bandeira,
});

const _branco = Colors.white;

// A chave também é o nome do arquivo em assets/marcas e o que vai para a API.
const Map<String, Banco> bancos = {
  'nubank': (
    nome: 'Nubank',
    claro: Color(0xFF9A2BE6),
    escuro: Color(0xFF52098A),
    tinta: _branco,
    bandeira: 'mastercard',
  ),
  'itau': (
    nome: 'Itaú',
    claro: Color(0xFFF27A0A),
    escuro: Color(0xFF963D00),
    tinta: _branco,
    bandeira: 'mastercard',
  ),
  'bradesco': (
    nome: 'Bradesco',
    claro: Color(0xFFE0153A),
    escuro: Color(0xFF7E0A2C),
    tinta: _branco,
    bandeira: 'visa',
  ),
  'santander': (
    nome: 'Santander',
    claro: Color(0xFFF01A1A),
    escuro: Color(0xFF8E0000),
    tinta: _branco,
    bandeira: 'mastercard',
  ),
  'bb': (
    nome: 'Banco do Brasil',
    claro: Color(0xFFFFEA3D),
    escuro: Color(0xFFF2C400),
    tinta: Color(0xFF1B2470),
    bandeira: 'visa',
  ),
  'caixa': (
    nome: 'Caixa',
    claro: Color(0xFF1580D0),
    escuro: Color(0xFF063C70),
    tinta: _branco,
    bandeira: 'elo',
  ),
  'inter': (
    nome: 'Inter',
    claro: Color(0xFFFF8412),
    escuro: Color(0xFF9E4400),
    tinta: _branco,
    bandeira: 'mastercard',
  ),
  'c6': (
    nome: 'C6 Bank',
    claro: Color(0xFF454548),
    escuro: Color(0xFF0E0E10),
    tinta: _branco,
    bandeira: 'mastercard',
  ),
  'mercadopago': (
    nome: 'Mercado Pago',
    claro: Color(0xFF2DB5F5),
    escuro: Color(0xFF0A4E86),
    tinta: _branco,
    bandeira: 'visa',
  ),
  'picpay': (
    nome: 'PicPay',
    claro: Color(0xFF1FD17A),
    escuro: Color(0xFF05613A),
    tinta: _branco,
    bandeira: 'mastercard',
  ),
  'pagbank': (
    nome: 'PagBank',
    claro: Color(0xFFF5F08A),
    escuro: Color(0xFFB4D64B),
    tinta: Color(0xFF12261C),
    bandeira: 'visa',
  ),
  'neon': (
    nome: 'Neon',
    claro: Color(0xFF12B4F5),
    escuro: Color(0xFF0648A0),
    tinta: _branco,
    bandeira: 'visa',
  ),
  'btg': (
    nome: 'BTG Pactual',
    claro: Color(0xFF14488F),
    escuro: Color(0xFF04142F),
    tinta: _branco,
    bandeira: 'mastercard',
  ),
  'xp': (
    nome: 'XP',
    claro: Color(0xFF3A3A3D),
    escuro: Color(0xFF050505),
    tinta: _branco,
    bandeira: 'visa',
  ),
  'pan': (
    nome: 'Banco Pan',
    claro: Color(0xFF1AB2FF),
    escuro: Color(0xFF0560A5),
    tinta: _branco,
    bandeira: 'mastercard',
  ),
  'sicoob': (
    nome: 'Sicoob',
    claro: Color(0xFF0A6A70),
    escuro: Color(0xFF00272C),
    tinta: _branco,
    bandeira: 'mastercard',
  ),
  'sicredi': (
    nome: 'Sicredi',
    claro: Color(0xFF48A832),
    escuro: Color(0xFF14532A),
    tinta: _branco,
    bandeira: 'mastercard',
  ),
  'bv': (
    nome: 'BV',
    claro: Color(0xFF3F6BE0),
    escuro: Color(0xFF16287A),
    tinta: _branco,
    bandeira: 'visa',
  ),
  'magalu': (
    nome: 'Luiza',
    claro: Color(0xFF1A8CFF),
    escuro: Color(0xFF0046A0),
    tinta: _branco,
    bandeira: 'mastercard',
  ),
  'renner': (
    nome: 'Renner',
    claro: Color(0xFFD9202E),
    escuro: Color(0xFF7A0A14),
    tinta: _branco,
    bandeira: 'visa',
  ),
  'atacadao': (
    nome: 'Atacadão',
    claro: Color(0xFF1E9E52),
    escuro: Color(0xFF0A5229),
    tinta: _branco,
    bandeira: 'mastercard',
  ),
  'carrefour': (
    nome: 'Carrefour',
    claro: Color(0xFF2E6FE0),
    escuro: Color(0xFF0B2F80),
    tinta: _branco,
    bandeira: 'mastercard',
  ),
};

const Map<String, String> bandeiras = {
  'mastercard': 'Mastercard',
  'visa': 'Visa',
  'elo': 'Elo',
  'amex': 'Amex',
  'hipercard': 'Hipercard',
};

// Banco que esta versão do app não conhece cai na cor lisa.
({Color claro, Color escuro, Color tinta}) _coresDe(CartaoDeCredito cartao) {
  if (bancos[cartao.banco] case final b?) {
    return (claro: b.claro, escuro: b.escuro, tinta: b.tinta);
  }
  final (claro, escuro) = coresDosCartoes[cartao.cor % coresDosCartoes.length];
  return (claro: claro, escuro: escuro, tinta: _branco);
}

LinearGradient _fundoDe(CartaoDeCredito cartao) {
  final c = _coresDe(cartao);
  return LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [c.claro, c.escuro],
  );
}

Widget _marca(String arquivo, {Color? cor, Alignment alinhar = .center}) =>
    Image.asset(
      'assets/marcas/$arquivo.png',
      color: cor,
      fit: BoxFit.contain,
      alignment: alinhar,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
    );

class MiniCartao extends StatelessWidget {
  final CartaoDeCredito cartao;
  final double largura;
  const MiniCartao(this.cartao, {super.key, this.largura = 40});

  @override
  Widget build(BuildContext context) => Container(
    width: largura,
    height: largura / 1.5,
    padding: EdgeInsets.all(largura / 8),
    decoration: BoxDecoration(
      gradient: _fundoDe(cartao),
      borderRadius: BorderRadius.circular(largura / 6.5),
    ),
    child: bancos.containsKey(cartao.banco) ? _marca(cartao.banco!) : null,
  );
}

// Só o banco, sem um cartão cadastrado.
Widget marcaDoBanco(String banco) => MiniCartao(
  CartaoDeCredito(nome: '', banco: banco, fechamento: 1, vencimento: 10),
);

// O cartão desenhado na proporção do de plástico.
class CartaoVisual extends StatelessWidget {
  static const largura = 304.0;

  final CartaoDeCredito cartao;
  final Fatura? fatura; // sem ela é só a prévia, na hora de cadastrar
  final int usado;
  final DateTime hoje;
  const CartaoVisual(
    this.cartao, {
    super.key,
    this.fatura,
    this.usado = 0,
    required this.hoje,
  });

  // Cresce junto com a letra que a pessoa escolheu no aparelho.
  static double altura(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(192);

  @override
  Widget build(BuildContext context) {
    final tinta = _coresDe(cartao).tinta;
    final banco = bancos[cartao.banco];
    final claro = tinta == _branco;
    final raio = BorderRadius.circular(22);
    return Container(
      width: largura,
      height: altura(context),
      decoration: BoxDecoration(
        gradient: _fundoDe(cartao),
        borderRadius: raio,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 24,
            spreadRadius: -8,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      // A borda clara por cima é a luz batendo na quina do plástico.
      foregroundDecoration: BoxDecoration(
        borderRadius: raio,
        border: Border.all(color: _branco.withValues(alpha: 0.18)),
      ),
      child: ClipRRect(
        borderRadius: raio,
        child: CustomPaint(
          painter: const _Reflexo(),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (banco != null)
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 104),
                        child: SizedBox(
                          height: 28,
                          child: _marca(cartao.banco!, alinhar: .centerLeft),
                        ),
                      ),
                    if (banco != null) const SizedBox(width: 12),
                    Expanded(
                      child: Align(
                        alignment: banco == null
                            ? Alignment.centerLeft
                            : Alignment.centerRight,
                        child: Text(
                          // O nome do banco já está na marca.
                          cartao.nome == banco?.nome ? '' : cartao.nome,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: letra(context, 15, peso: 700, cor: tinta),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(Icons.contactless_rounded, size: 24, color: tinta),
                  ],
                ),
                const SizedBox(height: 16),
                const CustomPaint(size: Size(34, 25), painter: _Chip()),
                const Spacer(),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(child: _textos(context, tinta)),
                    const SizedBox(width: 12),
                    if (bandeiras.containsKey(cartao.bandeira))
                      SizedBox(
                        width: 58,
                        height: 30,
                        child: _marca(
                          cartao.bandeira == 'elo' && !claro
                              ? 'elo_escuro'
                              : cartao.bandeira!,
                          cor: const {'visa', 'amex'}.contains(cartao.bandeira)
                              ? tinta
                              : null,
                          alinhar: .bottomRight,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _textos(BuildContext context, Color tinta) {
    final limite = cartao.limite;
    final fatura = this.fatura;
    if (fatura == null) {
      return Text(
        cartao.vencimento ==
                0 // cartão novo, ainda sem os dias
            ? 'Que dia vence?'
            : 'Fecha dia ${cartao.fechamento} · vence dia ${cartao.vencimento}',
        style: letra(context, 12, cor: tinta),
      );
    }
    final vence = fatura.vencimento;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Fatura de ${nomeDoMes(fatura.mes)}',
          style: letra(context, 12, cor: tinta),
        ),
        FittedBox(
          child: Text(
            formatarDinheiro(fatura.total),
            style: letra(context, 24, peso: 800, cor: tinta),
          ),
        ),
        if (limite != null) ...[
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: (usado / limite).clamp(0, 1).toDouble(),
              minHeight: 4,
              color: tinta,
              backgroundColor: tinta.withValues(alpha: 0.25),
            ),
          ),
        ],
        const SizedBox(height: 5),
        if (fatura.vencida(hoje))
          // Vermelho puro sumiria na cor de alguns bancos: vai com fundo.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: Cores.claro.gasto,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _branco),
            ),
            child: Text(
              'Venceu em ${vence.day} de ${mesCurto(vence)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: letra(context, 12, peso: 700, cor: _branco),
            ),
          )
        else
          Text(
            fatura.paga
                ? 'Paga'
                : limite == null
                ? 'Vence em ${vence.day} de ${mesCurto(vence)}'
                : usado > limite
                ? 'Passou ${formatarDinheiro(usado - limite)} do limite'
                : 'Vence ${vence.day}/${vence.month} · livre ${formatarDinheiro(limite - usado)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: letra(context, 12, cor: tinta),
          ),
      ],
    );
  }
}

// Duas faixas de luz bem leves, como a do plástico inclinado.
class _Reflexo extends CustomPainter {
  const _Reflexo();

  @override
  void paint(Canvas canvas, Size s) {
    final luz = Paint()..color = _branco.withValues(alpha: 0.06);
    canvas.drawCircle(Offset(s.width * 0.95, -s.height * 0.1), s.height, luz);
    canvas.drawCircle(
      Offset(s.width * 1.05, s.height * 0.15),
      s.height * 0.62,
      luz,
    );
  }

  @override
  bool shouldRepaint(_Reflexo antigo) => false;
}

class _Chip extends CustomPainter {
  const _Chip();

  @override
  void paint(Canvas canvas, Size s) {
    final placa = RRect.fromRectAndRadius(
      Offset.zero & s,
      const Radius.circular(6),
    );
    canvas.drawRRect(
      placa,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF7E3A8), Color(0xFFC99A3F), Color(0xFFEBCB7E)],
        ).createShader(Offset.zero & s),
    );
    final risco = Paint()
      ..color = const Color(0x8C5C3F0C)
      ..style = PaintingStyle.stroke;
    final (l, a) = (s.width, s.height);
    canvas
      ..drawRRect(
        RRect.fromLTRBR(
          l * .34,
          a * .26,
          l * .66,
          a * .74,
          const Radius.circular(4),
        ),
        risco,
      )
      ..drawLine(Offset(0, a / 2), Offset(l * .34, a / 2), risco)
      ..drawLine(Offset(l * .66, a / 2), Offset(l, a / 2), risco)
      ..drawLine(Offset(l / 2, 0), Offset(l / 2, a * .26), risco)
      ..drawLine(Offset(l / 2, a * .74), Offset(l / 2, a), risco)
      ..drawRRect(placa.deflate(0.5), risco);
  }

  @override
  bool shouldRepaint(_Chip antigo) => false;
}
