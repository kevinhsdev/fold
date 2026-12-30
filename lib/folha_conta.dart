// =====================================================================
// folha_conta.dart: entrar, criar a conta, ver se está tudo salvo e sair.
// =====================================================================

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'componentes.dart';
import 'conta.dart';
import 'transacao.dart' show relogio;
import 'folha_privacidade.dart';
import 'tema.dart';

// Ícone e frase de cada estado, usados aqui e no botão do Início.
(IconData, String) descreverConta(EstadoDaConta estado) => switch (estado) {
  EstadoDaConta.fora => (Icons.person_rounded, 'Entrar ou criar conta'),
  EstadoDaConta.enviando => (Icons.cloud_sync_rounded, 'Sincronizando'),
  EstadoDaConta.emDia => (Icons.cloud_done_rounded, 'Tudo salvo na sua conta'),
  EstadoDaConta.semConexao => (
    Icons.cloud_off_rounded,
    'Sem conexão. Está salvo no aparelho',
  ),
  EstadoDaConta.comErro => (
    Icons.error_rounded,
    'Não deu para sincronizar agora',
  ),
  EstadoDaConta.expirada => (
    Icons.lock_rounded,
    'Entre de novo para continuar',
  ),
  EstadoDaConta.recusado => (
    Icons.error_rounded,
    'Nem tudo coube na sua conta',
  ),
  EstadoDaConta.perguntar => (
    Icons.help_rounded,
    'Sua conta voltou sem parte dos dados',
  ),
};

class FolhaConta extends StatelessWidget {
  final Conta conta;
  final String nome; // já respondido no primeiro acesso
  final bool jaTenho;
  final VoidCallback? aoVerCopia; // guardar ou trazer um arquivo com tudo
  const FolhaConta(
    this.conta, {
    super.key,
    this.nome = '',
    this.jaTenho = false,
    this.aoVerCopia,
  });

  @override
  Widget build(BuildContext context) => Folha(
    child: ListenableBuilder(
      listenable: Listenable.merge([conta, conta.carteira]),
      builder: (context, _) => Column(
        children: [
          TopoDaFolha(
            centro: Text(
              'Sua conta',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: Cores.de(context).tinta,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              children: [
                if (conta.conectada) _Conectada(conta),
                if (!conta.conectada || conta.estado == EstadoDaConta.expirada)
                  _Formulario(conta, nome: nome, jaTenho: jaTenho),
                if (conta.conectada) _Sair(conta),
                if (aoVerCopia case final ver?)
                  _BotaoDeTexto(
                    'Cópia de segurança',
                    aoTocar: () {
                      Navigator.pop(context);
                      ver();
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _Formulario extends StatefulWidget {
  final Conta conta;
  final String nome;
  final bool jaTenho;
  const _Formulario(this.conta, {required this.nome, required this.jaTenho});

  @override
  State<_Formulario> createState() => _FormularioState();
}

class _FormularioState extends State<_Formulario> {
  late final _nome = TextEditingController(text: widget.nome);
  late final _email = TextEditingController(text: widget.conta.email);
  final _senha = TextEditingController();
  final _codigo = TextEditingController();
  late bool _nova = !widget.conta.conectada && !widget.jaTenho;
  // Esqueceu a senha: primeiro pede o código, depois escolhe a nova.
  bool _esqueceu = false, _codigoEnviado = false;
  bool _semEmail = false; // esqueceu, e o servidor ainda não manda e-mail
  bool _mostrar = false, _ocupado = false, _demorando = false;
  String? _erro;

  @override
  void dispose() {
    _nome.dispose();
    _email.dispose();
    _senha.dispose();
    _codigo.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    if (_ocupado) return;
    final pedindo = _esqueceu && !_codigoEnviado;
    final falta = _nova && _nome.text.trim().isEmpty
        ? 'Diga como quer ser chamado(a).'
        : !_email.text.contains('@')
        ? 'Confira o e-mail.'
        : pedindo
        ? null
        : _esqueceu && !RegExp(r'^\d{6}$').hasMatch(_codigo.text.trim())
        ? 'O código tem 6 números.'
        : (_nova || _esqueceu) && _senha.text.length < 8
        ? 'A senha precisa de pelo menos 8 caracteres.'
        : _senha.text.isEmpty
        ? 'Digite a senha.'
        : null;
    if (falta != null) return setState(() => _erro = falta);
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    // Sem aviso, a espera do servidor acordando parece travamento.
    final aviso = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _demorando = true);
    });
    final email = _email.text.trim();
    final erro = pedindo
        ? await widget.conta.pedirCodigo(email)
        : _esqueceu
        ? await widget.conta.trocarSenha(
            email,
            _codigo.text.trim(),
            _senha.text,
          )
        : await widget.conta.entrar(
            email,
            _senha.text,
            nome: _nova ? _nome.text.trim() : null,
          );
    aviso.cancel();
    // O navegador ou o celular oferece guardar a senha.
    if (erro == null && !pedindo) TextInput.finishAutofillContext();
    if (!mounted) return;
    setState(() {
      _ocupado = _demorando = false;
      _erro = erro;
      if (pedindo && erro == null) _codigoEnviado = true;
    });
  }

  Widget _apoio(String texto) => Text(
    texto,
    textAlign: TextAlign.center,
    style: letra(context, 14, peso: 500, suave: true).copyWith(height: 1.45),
  );

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final renovar = widget.conta.conectada;
    final levar = widget.conta.carteira.todas.where((t) => !t.exemplo).length;
    final texto = TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w600,
      color: cores.tinta,
    );
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_esqueceu) ...[
            Text(
              _codigoEnviado
                  ? 'Se ${_email.text.trim()} tiver conta, o código chega em instantes. Ele vale por 15 minutos.'
                  : 'Enviamos um código de 6 números para o seu e-mail.',
              textAlign: TextAlign.center,
              style: letra(
                context,
                14,
                peso: 500,
                suave: true,
              ).copyWith(height: 1.45),
            ),
            const SizedBox(height: 16),
          ] else if (!renovar) ...[
            Text(
              'O mesmo Fold em todo aparelho',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
                color: cores.tinta,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              levar == 0
                  ? 'A conta é opcional. Sem ela, o Fold continua funcionando só neste aparelho.'
                  : 'A conta é opcional. ${levar == 1 ? 'O lançamento deste aparelho vai' : 'Os $levar lançamentos deste aparelho vão'} junto com você.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                height: 1.45,
                fontWeight: FontWeight.w500,
                color: cores.tintaSuave,
              ),
            ),
            const SizedBox(height: 20),
            Alternador(
              opcoes: const ['Criar conta', 'Já tenho'],
              atual: _nova ? 0 : 1,
              aoMudar: (i) => setState(() {
                _nova = i == 0;
                _erro = null;
              }),
            ),
            const SizedBox(height: 12),
            if (_nova) ...[
              TextField(
                controller: _nome,
                style: texto,
                maxLength: 100,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.name],
                decoration: decorarCampo(cores, 'Nome'),
              ),
              const SizedBox(height: 8),
            ],
          ],
          if (!renovar && !_codigoEnviado) ...[
            TextField(
              controller: _email,
              style: texto,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              decoration: decorarCampo(cores, 'E-mail'),
            ),
            const SizedBox(height: 8),
          ],
          if (_codigoEnviado) ...[
            TextField(
              controller: _codigo,
              style: texto,
              maxLength: 6,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.oneTimeCode],
              decoration: decorarCampo(cores, 'Código de 6 números'),
            ),
            const SizedBox(height: 8),
          ],
          if (!_esqueceu || _codigoEnviado) ...[
            TextField(
              controller: _senha,
              style: texto,
              obscureText: !_mostrar,
              maxLength: 72,
              textInputAction: TextInputAction.done,
              autofillHints: [
                _nova || _esqueceu
                    ? AutofillHints.newPassword
                    : AutofillHints.password,
              ],
              onSubmitted: (_) => _enviar(),
              decoration: decorarCampo(
                cores,
                _esqueceu
                    ? 'Senha nova (8 caracteres ou mais)'
                    : _nova
                    ? 'Senha (8 caracteres ou mais)'
                    : 'Senha',
                noFim: Toque(
                  aoTocar: () => setState(() => _mostrar = !_mostrar),
                  rotulo: _mostrar ? 'Esconder senha' : 'Mostrar senha',
                  child: SizedBox.square(
                    dimension: 48,
                    child: Icon(
                      _mostrar
                          ? Icons.visibility_off_rounded
                          : Icons.visibility_rounded,
                      size: 20,
                      color: cores.tintaSuave,
                    ),
                  ),
                ),
              ),
            ),
          ],
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                _demorando
                    ? 'Acordando o servidor. Pode levar até 2 minutos.'
                    : _erro ?? '',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _demorando ? cores.tintaSuave : cores.gasto,
                ),
              ),
            ),
          ),
          BotaoPrincipal(
            _esqueceu
                ? (_codigoEnviado ? 'Trocar a senha e entrar' : 'Enviar código')
                : _nova
                ? 'Criar minha conta'
                : 'Entrar',
            aoTocar: _enviar,
            ocupado: _ocupado,
          ),
          if (_nova) ...[
            if (!widget.conta.mandaEmail) ...[
              const SizedBox(height: 10),
              _apoio(
                'Guarde bem a senha. Ainda não dá para trocar por e-mail.',
              ),
            ],
            _BotaoDeTexto(
              nomeDaPrivacidade,
              aoTocar: () =>
                  subirPorCima<void>(context, const FolhaPrivacidade()),
            ),
          ] else if (!widget.conta.mandaEmail) ...[
            _BotaoDeTexto(
              'Não lembro a senha',
              aoTocar: () => setState(() => _semEmail = !_semEmail),
            ),
            if (_semEmail)
              Semantics(
                liveRegion: true,
                child: _apoio(
                  'Ainda não dá para trocar a senha por e-mail. Veja se o celular ou o navegador guardou a senha. ${renovar ? 'Seus lançamentos continuam aqui, mas param de ir para a conta. Antes de sair dela, guarde uma cópia em Ajustes, Cópia de segurança.' : 'Se outro aparelho seu ainda tem o Fold aberto, guarde uma cópia por lá, em Ajustes, Cópia de segurança. Com ela você traz tudo para cá.'}',
                ),
              ),
          ] else
            _BotaoDeTexto(
              _esqueceu ? 'Voltar' : 'Esqueci a senha',
              aoTocar: () => setState(() {
                _esqueceu = !_esqueceu;
                _codigoEnviado = false;
                _senha.clear();
                _erro = null;
              }),
            ),
        ],
      ),
    );
  }
}

class _Conectada extends StatelessWidget {
  final Conta conta;
  const _Conectada(this.conta);

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final (icone, frase) = descreverConta(conta.estado);
    final faltam = conta.carteira.pendentes;
    final parado =
        conta.estado == EstadoDaConta.semConexao ||
        conta.estado == EstadoDaConta.comErro;
    final cor = switch (conta.estado) {
      EstadoDaConta.emDia => cores.entrada,
      EstadoDaConta.comErro ||
      EstadoDaConta.expirada ||
      EstadoDaConta.recusado ||
      EstadoDaConta.perguntar => cores.gasto,
      _ => cores.tintaSuave,
    };
    return Column(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: cor.withValues(alpha: 0.16),
          ),
          child: AnimatedSwitcher(
            duration: duracao(context, 180),
            child: Icon(icone, key: ValueKey(icone), size: 30, color: cor),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          conta.email!,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
            color: cores.tinta,
          ),
        ),
        const SizedBox(height: 4),
        Semantics(
          liveRegion: true,
          child: Text(
            conta.estado == EstadoDaConta.emDia &&
                    conta.carteira.saldosEmDuvida(relogio()).isNotEmpty
                ? 'Falta dizer, no Início, quanto você tem hoje. O saldo daqui e o da conta são diferentes.'
                : parado && faltam > 0
                ? '$frase.\n${faltam == 1 ? 'Falta enviar 1 mudança' : 'Faltam enviar $faltam mudanças'}.'
                : '$frase.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              height: 1.45,
              fontWeight: FontWeight.w600,
              color: cores.tintaSuave,
            ),
          ),
        ),
        for (final r in conta.carteira.recusados.take(5)) ...[
          const SizedBox(height: 8),
          Text(
            'O servidor não aceitou "${r.nome}". ${r.motivo} Ele está salvo só neste aparelho. Corrija e ele sobe sozinho.',
            textAlign: TextAlign.center,
            style: letra(context, 14, cor: cores.gasto).copyWith(height: 1.45),
          ),
        ],
        const SizedBox(height: 20),
        if (conta.estado == EstadoDaConta.perguntar)
          PerguntaDaConta(conta)
        else if (conta.estado != EstadoDaConta.expirada)
          BotaoPrincipal(
            'Sincronizar agora',
            aoTocar: conta.sincronizar,
            ocupado: conta.estado == EstadoDaConta.enviando,
            discreto: !parado,
          ),
      ],
    );
  }
}

// O servidor respondeu sem coisas que este aparelho tem. Pode ser certo (ela
// apagou no outro) ou não (o servidor perdeu): só ela sabe.
class PerguntaDaConta extends StatelessWidget {
  final Conta conta;
  const PerguntaDaConta(this.conta, {super.key});

  @override
  Widget build(BuildContext context) {
    final n = conta.somem;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${n == 1 ? '1 item deste aparelho não está' : '$n itens deste aparelho não estão'} na sua conta. Se você não apagou em outro aparelho, mantenha. Nada mudou aqui ainda.',
          style: letra(context, 14, suave: true).copyWith(height: 1.45),
        ),
        const SizedBox(height: 14),
        BotaoPrincipal(
          'Manter o que está aqui',
          aoTocar: () => conta.responder(manter: true),
        ),
        const SizedBox(height: 8),
        BotaoPrincipal(
          'Eu apaguei, pode tirar',
          discreto: true,
          aoTocar: () => conta.responder(manter: false),
        ),
      ],
    );
  }
}

class _BotaoDeTexto extends StatelessWidget {
  final String texto;
  final VoidCallback aoTocar;
  final Color? cor;
  const _BotaoDeTexto(this.texto, {required this.aoTocar, this.cor});

  @override
  Widget build(BuildContext context) => Toque(
    aoTocar: aoTocar,
    rotulo: texto,
    raio: 24,
    child: Container(
      height: 48,
      alignment: Alignment.center,
      child: Text(texto, style: letra(context, 15, peso: 700, cor: cor)),
    ),
  );
}

class _Sair extends StatefulWidget {
  final Conta conta;
  const _Sair(this.conta);

  @override
  State<_Sair> createState() => _SairState();
}

class _SairState extends State<_Sair> {
  bool _perderia = false; // tentou sair e ainda há mudanças só aqui

  Future<void> _sair() async {
    final navegador = Navigator.of(context);
    final saiu = await widget.conta.sair(mesmoAssim: _perderia);
    if (!mounted) return;
    saiu ? navegador.pop() : setState(() => _perderia = true);
  }

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    final perderia =
        _perderia &&
        (widget.conta.carteira.pendentes > 0 || widget.conta.somem > 0);
    final texto = perderia ? 'Sair e perder o que falta' : 'Sair da conta';
    return Column(
      children: [
        const SizedBox(height: 8),
        _BotaoDeTexto(texto, aoTocar: _sair, cor: cores.gasto),
        Text(
          perderia
              ? 'Parte dos lançamentos ainda não chegou à sua conta. Se sair agora, ela se perde.'
              : 'Ao sair, os lançamentos saem deste aparelho e continuam guardados na conta.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            height: 1.45,
            fontWeight: FontWeight.w500,
            color: cores.tintaSuave,
          ),
        ),
        if (widget.conta.estado != EstadoDaConta.expirada) ...[
          const SizedBox(height: 8),
          _Seguranca(widget.conta),
        ],
      ],
    );
  }
}

// O que se usa raramente, e por isso fica fechado: desconectar os outros
// aparelhos e apagar a conta.
class _Seguranca extends StatefulWidget {
  final Conta conta;
  const _Seguranca(this.conta);

  @override
  State<_Seguranca> createState() => _SegurancaState();
}

class _SegurancaState extends State<_Seguranca> {
  final _senha = TextEditingController();
  bool _aberta = false, _apagando = false, _ocupado = false;
  String? _aviso;

  @override
  void dispose() {
    _senha.dispose();
    super.dispose();
  }

  Future<void> _fazer(
    Future<String?> Function() acao, {
    String? deuCerto,
  }) async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    final erro = await acao();
    if (!mounted) return;
    setState(() {
      _ocupado = false;
      _aviso = erro ?? deuCerto;
    });
  }

  Future<void> _excluir() async {
    if (_senha.text.isEmpty) {
      return setState(() => _aviso = 'Digite a senha para confirmar.');
    }
    final navegador = Navigator.of(context);
    await _fazer(() => widget.conta.excluir(_senha.text));
    if (mounted && !widget.conta.conectada) navegador.pop();
  }

  @override
  Widget build(BuildContext context) {
    final cores = Cores.de(context);
    if (!_aberta) {
      return _BotaoDeTexto(
        'Segurança',
        aoTocar: () => setState(() => _aberta = true),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        BotaoPrincipal(
          'Sair dos outros aparelhos',
          discreto: true,
          ocupado: _ocupado && !_apagando,
          aoTocar: () => _fazer(
            widget.conta.sairDosOutros,
            deuCerto: 'Só este aparelho continua conectado.',
          ),
        ),
        if (_apagando) ...[
          const SizedBox(height: 16),
          Text(
            'Isto apaga a conta e tudo o que está nela, em todos os aparelhos. Não dá para desfazer.',
            textAlign: TextAlign.center,
            style: letra(context, 13, cor: cores.gasto).copyWith(height: 1.45),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _senha,
            obscureText: true,
            maxLength: 72,
            autofillHints: const [AutofillHints.password],
            onSubmitted: (_) => _excluir(),
            style: letra(context, 15),
            decoration: decorarCampo(cores, 'Sua senha'),
          ),
        ],
        Semantics(
          liveRegion: true,
          child: Padding(
            padding: EdgeInsets.only(top: _aviso == null ? 0 : 10),
            child: Text(
              _aviso ?? '',
              textAlign: TextAlign.center,
              style: letra(context, _aviso == null ? 1 : 13),
            ),
          ),
        ),
        _BotaoDeTexto(
          _apagando ? 'Apagar a conta para sempre' : 'Apagar minha conta',
          cor: cores.gasto,
          aoTocar: _apagando
              ? _excluir
              : () => setState(() => _apagando = true),
        ),
      ],
    );
  }
}
