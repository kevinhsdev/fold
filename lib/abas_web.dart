// O navegador avisa com o evento "storage" as OUTRAS abas do mesmo site.
import 'dart:js_interop';

@JS('window.addEventListener')
external void _ouvir(String evento, JSFunction aoAcontecer);

extension type _Mudanca(JSObject _) implements JSObject {
  external String? get key; // null: limparam tudo
}

@JS('window.open')
external JSObject? _abrir(String endereco, String onde);

// False: o navegador não deixou.
bool abrirOutraAba(String endereco) => _abrir(endereco, '_blank') != null;

void ouvirOutrasAbas(void Function() aoMudar) => _ouvir(
  'storage',
  ((_Mudanca m) {
    if (m.key?.startsWith('flutter.') ?? true) aoMudar();
  }).toJS,
);
