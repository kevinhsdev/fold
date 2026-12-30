// =====================================================================
// folha_ajustes.dart: conta, lembretes, importar, cópia, tema e ajuda, com nome.
// =====================================================================

import 'package:material_ui/material_ui.dart';
import 'bancos.dart' show AvisoDasMarcas;
import 'carteira.dart';
import 'componentes.dart';
import 'conta.dart';
import 'aparelho.dart';
import 'folha_conta.dart' show descreverConta;
import 'lembretes.dart';
import 'folha_privacidade.dart' show nomeDaPrivacidade;
import 'tema.dart';

// O que a folha devolve ao fechar: cada um abre a sua própria folha.
enum Ajuste { conta, importar, copia, contador, ajuda, privacidade }

class FolhaAjustes extends StatefulWidget {
  final Carteira carteira;
  final Conta conta;
  final Lembretes lembretes;
  const FolhaAjustes(this.carteira, this.conta, this.lembretes, {super.key});

  @override
  State<FolhaAjustes> createState() => _FolhaAjustesState();
}

class _FolhaAjustesState extends State<FolhaAjustes> {
  late final _nome = TextEditingController(text: widget.carteira.nomeDaPessoa);

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final (icone, situacao) = descreverConta(widget.conta.estado);
    Widget linha(
      IconData icone,
      String titulo,
      String detalhe,
      Ajuste ajuste, {
      String? rotulo,
      Color? cor,
    }) => LinhaDeItem(
      icone: IconeRedondo(icone, cor: cor),
      titulo: titulo,
      detalhe: detalhe,
      linhasDoDetalhe: 2,
      corDoDetalhe: cor,
      valor: '',
      rotulo: rotulo,
      seta: Icon(Icons.chevron_right_rounded, color: cores.tintaSuave),
      aoTocar: () => Navigator.pop(context, ajuste),
    );

    return Folha(
      child: Column(
        children: [
          const TopoDaFolha(centro: TituloDaFolha('Ajustes')),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.conta.disponivel)
                  linha(
                    icone,
                    'Conta na internet',
                    situacao,
                    Ajuste.conta,
                    rotulo: widget.conta.conectada
                        ? 'Conta: $situacao'
                        : situacao,
                    cor: contaPedeAtencao(widget.conta) ? cores.gasto : null,
                  ),
                if (widget.lembretes.disponivel) _lembretes(cores),
                linha(
                  Icons.upload_file_rounded,
                  'Trazer extrato ou planilha',
                  'Do banco ou do seu computador',
                  Ajuste.importar,
                  rotulo: 'Importar extrato ou planilha',
                ),
                linha(
                  Icons.save_rounded,
                  'Cópia de segurança',
                  'Guarde ou traga de volta tudo o que está aqui',
                  Ajuste.copia,
                  rotulo: 'Cópia de segurança',
                ),
                linha(
                  Icons.table_view_rounded,
                  'Planilha para o contador',
                  'Os lançamentos de um período, para abrir no Excel',
                  Ajuste.contador,
                  rotulo: 'Planilha para o contador',
                ),
                linha(
                  Icons.question_mark_rounded,
                  'Como usar o Fold',
                  'Um gasto de exemplo, em um minuto',
                  Ajuste.ajuda,
                  rotulo: 'Como usar o Fold',
                ),
                linha(
                  Icons.lock_rounded,
                  'Privacidade',
                  nomeDaPrivacidade,
                  Ajuste.privacidade,
                  rotulo: 'Privacidade',
                ),
                LinhaQueAbre(
                  icone: const IconeRedondo(Icons.person_rounded),
                  titulo: 'Seu nome',
                  detalhe: _nome.text.isEmpty
                      ? 'Como quer ser chamado aqui'
                      : _nome.text,
                  filhos: [
                    TextField(
                      controller: _nome,
                      maxLength: 40,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.done,
                      onChanged: (v) =>
                          setState(() => widget.carteira.chamar(v.trim())),
                      style: letra(context, 15),
                      decoration: decorarCampo(cores, 'Seu nome'),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 16, 8, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 8,
                    children: [
                      Text('Cores', style: letra(context, 15, peso: 700)),
                      ValueListenableBuilder(
                        valueListenable: modoDoTema,
                        builder: (context, modo, _) => Alternador(
                          opcoes: const ['Do aparelho', 'Claras', 'Escuras'],
                          atual: modo.index,
                          aoMudar: (i) =>
                              escolherTema(escuro: i == 0 ? null : i == 2),
                        ),
                      ),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(8, 20, 8, 0),
                  child: AvisoDasMarcas(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Tocar liga, e só então o Android pergunta. Se ele não deixar, a linha diz.
  Widget _lembretes(Cores cores) => ListenableBuilder(
    listenable: widget.lembretes,
    builder: (context, _) {
      final l = widget.lembretes;
      void mudar() => l.bloqueado
          ? Aparelho.abrirAjustesDeAvisos()
          : l.ligado
          ? l.desligar()
          : l.ligar();
      return LinhaDeItem(
        icone: const IconeRedondo(Icons.notifications_rounded),
        titulo: 'Lembretes neste celular',
        detalhe: l.bloqueado
            ? 'O Android não deixa o Fold avisar. Toque para liberar'
            : l.ligado
            ? 'Ligados. Chegam de manhã, perto das $horaDoLembrete h'
            : 'Conta que vence, fatura que fecha e prazo do Pix',
        linhasDoDetalhe: 2,
        corDoDetalhe: l.bloqueado ? cores.gasto : null,
        valor: '',
        rotulo: l.bloqueado
            ? 'Liberar os lembretes nos ajustes do Android'
            : l.ligado
            ? 'Desligar os lembretes'
            : 'Ligar os lembretes',
        aoTocar: mudar,
        noFim: BotaoFeito(
          feito: l.ligado && !l.bloqueado,
          rotulo: 'Lembretes neste celular',
          aoTocar: l.ligado ? l.desligar : l.ligar,
        ),
      );
    },
  );
}

// A conta espera algo da pessoa: o botão de Ajustes ganha um ponto.
bool contaPedeAtencao(Conta conta) => switch (conta.estado) {
  EstadoDaConta.comErro ||
  EstadoDaConta.expirada ||
  EstadoDaConta.recusado ||
  EstadoDaConta.perguntar => true,
  _ => false,
};
