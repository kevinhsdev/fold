// =====================================================================
// folha_cobrar.dart: a mensagem para lembrar alguém do que deve. O Fold só
// escreve: quem escolhe o contato e envia, no WhatsApp, é a pessoa.
// =====================================================================

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'abas.dart';
import 'aparelho.dart';
import 'componentes.dart';
import 'tema.dart';
import 'transacao.dart';

String mensagemDeCobranca(String nome, List<Transacao> itens) {
  final total = formatarDinheiro(somar(itens, entrada: false));
  String item(Transacao t) => [
    t.descricao,
    if (t.parcela case final p?) 'parcela ${p.numero} de ${p.total}',
    '${t.data.day}/${t.data.month}',
  ].join(', ');
  return itens.length == 1
      ? 'Oi, $nome! Tudo bem? Passando para lembrar de $total (${item(itens.single)}). Quando puder, me manda? Obrigado(a)!'
      : [
          'Oi, $nome! Tudo bem? Passando para lembrar do que ficou comigo:',
          for (final t in itens)
            '• ${item(t)}: ${formatarDinheiro(t.centavos)}',
          'Total: $total. Quando puder, me manda? Obrigado(a)!',
        ].join('\n');
}

// O endereço oficial do WhatsApp para uma mensagem sem destinatário: ele abre
// a lista de contatos. https://faq.whatsapp.com/5913398998672934
String linkDoWhatsApp(String mensagem) =>
    'https://wa.me/?text=${Uri.encodeComponent(mensagem)}';

class FolhaCobrar extends StatefulWidget {
  final String nome;
  final List<Transacao> itens;
  const FolhaCobrar(this.nome, this.itens, {super.key});

  @override
  State<FolhaCobrar> createState() => _FolhaCobrarState();
}

class _FolhaCobrarState extends State<FolhaCobrar> {
  late final _mensagem = TextEditingController(
    text: mensagemDeCobranca(widget.nome, widget.itens),
  );
  String _aviso = '';

  @override
  void dispose() {
    _mensagem.dispose();
    super.dispose();
  }

  Future<void> _copiar(String aviso) async {
    await Clipboard.setData(ClipboardData(text: _mensagem.text));
    if (mounted) setState(() => _aviso = aviso);
  }

  Future<void> _abrir() async {
    final link = linkDoWhatsApp(_mensagem.text.trim());
    final abriu = Aparelho.disponivel
        ? await Aparelho.abrirLink(link)
        : abrirOutraAba(link);
    if (!abriu) {
      return _copiar('Não consegui abrir o WhatsApp. A mensagem foi copiada.');
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Folha(
    child: Column(
      children: [
        TopoDaFolha(centro: TituloDaFolha('Cobrar ${widget.nome}')),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _mensagem,
                minLines: 4,
                maxLines: 10,
                maxLength: 1000,
                textCapitalization: TextCapitalization.sentences,
                style: letra(context, 15, peso: 500).copyWith(height: 1.45),
                decoration: decorarCampo(Cores.de(context), 'Sua mensagem'),
              ),
              Semantics(
                liveRegion: true,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    _aviso.isEmpty
                        ? 'Mude o que quiser. Você escolhe o contato e envia: o Fold não manda nada sozinho.'
                        : _aviso,
                    textAlign: TextAlign.center,
                    style: letra(
                      context,
                      14,
                      peso: 500,
                      suave: _aviso.isEmpty,
                    ).copyWith(height: 1.45),
                  ),
                ),
              ),
              BotaoPrincipal('Abrir o WhatsApp', aoTocar: _abrir),
              const SizedBox(height: 8),
              BotaoPrincipal(
                'Copiar a mensagem',
                discreto: true,
                aoTocar: () => _copiar('Mensagem copiada.'),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
