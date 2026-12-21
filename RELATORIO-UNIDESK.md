# Entrega do UniDesk para Windows x64

**Revisão-base** `51e32937abebe71d2c797188e14c411c8791a03b`, com as alterações locais do UniDesk. O cliente Windows x64 1.5.5 (build 73) e o portátil foram compilados e verificados em 21/12/2026. A primeira sessão por ID com o hbbs de produção continua pendente de homologação.

## Resultados executados

| Verificação | Resultado observado |
|---|---|
| Chave pública | O decodificador Rust desta revisão aceitou a chave de 44 caracteres do perfil como Base64 canônico e retornou 32 bytes. A autenticação com o hbbs da Atentor ainda não foi ensaiada |
| Perfil nativo | `hbb_common` compilou em Windows x64. Um programa isolado carregou o TOML, o módulo de distribuição e o resolvedor real. Confirmou lista padrão de ID com um único servidor, API vazia, idioma, `UniDesk.toml`, `UniDesk2.toml`, pipe próprio e prioridade de configuração administrativa. Os dois testes de regressão de chave e relay passaram |
| Serviços externos | `srvunidesk.atentor.com` resolveu para `93.127.211.78`. Nesta estação, as conexões TCP às portas 21115 (NAT), 21116 (ID) e 21117 (relay) atingiram o tempo limite nas tentativas de 5 e 12 segundos. O website da Atentor e o repositório do fork responderam HTTP 200 na validação inicial. O endereço da GNU atingiu o tempo limite naquela validação. A distribuição leva uma cópia local da licença |
| Arte e ícones | 17 recursos gerados e conferidos. A repetição produziu arquivos idênticos. Nove tamanhos PNG e sete tamanhos ICO. Canto externo com alfa zero e amostra branca interna opaca. O PNG fornecido tinha branco quase opaco (alfa 254), normalizado nos recursos derivados |
| Rust e empacotador | O empacotador compilou em Release x64 com Cargo e lockfile. Cinco testes passaram. Com arquivos de teste, a descompressão reproduziu os dados e preservou o nome de entrada `UniDesk.exe` |
| Recursos PE | Nos dois executáveis de distribuição, o build verificou os nomes, a identidade da Atentor e os sete quadros de ícone diretamente nos recursos PE. O runner retornou `1.5.5` para `--version` e `2026-12-21 11:13` para `--build-date` |
| Distribuição | O executável portátil tem 26.633.216 bytes. A verificação independente localizou a carga na seção `.rdata`, descompactou as 105 entradas e comparou todos os 84.468.767 bytes com a pasta Release. A entrada é `UniDesk.exe`. Os hashes dos dois executáveis conferem com `SHA256SUMS.txt`. Os executáveis foram gerados sem assinatura Authenticode |
| Serviço e impressora | O controlador C++ do serviço compilou com MSVC x64, `/W4 /WX`. `cargo check --locked --offline -p remote_printer` passou. Nenhuma instalação, operação de serviço ou alteração de driver foi usada nesses testes |
| MSI opcional | O pré-processador executou em cópia isolada com um executável de teste que informa versão e data. Foram conferidos XML, produto, fabricante, UpgradeCode próprio, caminho do executável, ICO, licença e preservação do crédito no catálogo WiX. A instalação do MSI requer homologação |
| Interface | O Flutter compilou o código Dart em AOT, o runner e os plugins Windows em Release x64. O bundle contém `data/app.so` e os assets da marca. A inspeção do código cobriu a tela Sobre, os eventos de clique e o acesso às configurações de rede. A interação com as janelas ainda requer homologação |
| Build integrado | O comando `-Check` passou com Rust 1.75.0, Flutter 3.24.5, Dart 3.5.4, LLVM 15.0.6, VS 2022 e o bridge x64 da revisão. O vcpkg instalou 16 pacotes do manifesto. Um programa C executou chamadas de AOM, VPX, Opus, FFmpeg, libyuv e TurboJPEG. O Cargo compilou a DLL Rust em Release com `hwcodec,vram,flutter`. Os valores de ID, relay e chave pública do perfil foram encontrados na DLL |

A comparação inicial do ICO detectou que o compilador de recursos do Windows converte o número de planos de cor de 0 para 1. O verificador passou a aceitar essa representação documentada no código e continua exigindo igualdade dos bytes de cada imagem. O preparador MSI também deixava nomes comerciais em alguns caminhos e alterava o crédito de um comentário ao traduzir rótulos. A validação em cópia isolada cobre as correções de identidade e atribuição.

## Arquivos criados

- `branding/config.toml`, `branding/build_config.rs` e `src/distribution.rs` contêm o perfil, sua incorporação e sua aplicação pelo cliente Windows.
- `branding/icons/{16,24,32,48,64,128,256,512,1024}.png`, `flutter/assets/icon.ico`, `flutter/assets/icon.png` e `flutter/assets/logo.png` são derivados da imagem fornecida. A exceção no Git torna possível versionar o `Logo.png` original já presente na raiz.
- `build-unidesk.ps1`, `scripts/generate_icons.py`, `scripts/windows_brand.py`, `scripts/verify_windows_icon.py` e `scripts/test-connectivity.ps1` cobrem build, recursos Windows e diagnóstico.
- `README-UNIDESK.md` contém o preparo e os procedimentos de homologação. Este relatório registra a entrega local.

## Arquivos existentes e superfície de regressão

| Arquivos existentes alterados | Caminho afetado e motivo |
|---|---|
| `Cargo.toml`, `build.rs`, `build.py`, `.gitignore` | Alimentar o build Windows com o perfil, produzir os recursos corretos para o executável e distinguir fontes de artefatos |
| `src/lib.rs`, `src/common.rs`, `src/flutter_ffi.rs`, `src/core_main.rs` | Carregar a identidade antes das preferências no processo do cliente, no serviço e no bridge. Usar o perfil compilado, resolver a API e manter o canal de atualização da distribuição desativado |
| `src/client.rs`, `src/rendezvous_mediator.rs`, `src/ui_interface.rs`, `src/ui_session_interface.rs`, `src/updater/artifact.rs` | Validar a chave na conexão e no registro, determinar o relay efetivo, exibir a opção de rede, identificar o comando do produto e impedir a obtenção de binários do canal upstream |
| `src/platform/windows.rs`, `flutter/windows/runner/service_control.h`, `src/privacy_mode/win_topmost_window.rs` | Identificar registro, diretório, executável, atalhos, serviço e processo auxiliar durante instalação, atualização local, desinstalação e coexistência |
| `flutter/lib/common.dart`, `flutter/lib/desktop/pages/{connection_page,desktop_setting_page,install_page,server_page}.dart`, `flutter/lib/desktop/widgets/tabbar_widget.dart` | Renderizar marca, links, instalador, tela Sobre e títulos nas janelas desktop. Sem o perfil Windows os links e a página Sobre seguem os caminhos anteriores |
| `src/lang/*.rs` | O template e os catálogos completos receberam três chaves de texto para a nova tela. Português brasileiro e europeu têm tradução. O italiano mantém as entradas vazias e as chaves em inglês exibem o próprio texto |
| `src/ui.rs`, `src/ui/index.tis`, `src/ui/install.tis` | Dar à interface Sciter legada no Windows o ícone da janela, versão e data, links institucionais e licença do fork |
| `flutter/windows/CMakeLists.txt`, `flutter/windows/runner/{CMakeLists.txt,main.cpp,Runner.rc,resources/app_icon.ico}` | Nomear o alvo CMake, incluir a licença e os recursos PE, e usar o nome correto na detecção de janelas |
| `res/icon.ico`, `res/icon.png`, `res/tray-icon.ico` | Atualizar os recursos compartilhados utilizados pelo cliente. Outros alvos que consumam esses mesmos recursos visuais também verão a nova imagem |
| `libs/portable/{Cargo.toml,build.rs,generate.py,src/main.rs,src/res/label.png}` | Nomear o alvo Cargo, incorporar a marca e iniciar o executável interno correto. A biblioteca de compressão e o formato upstream do pacote foram mantidos |
| `res/msi/preprocess.py`, `res/msi/Package/{Package.wxs,Components/RustDesk.wxs}`, `res/msi/CustomActions/{CustomActions.cpp,RemotePrinter.cpp}`, `libs/remote_printer/src/setup/setup.rs` | Aplicar identidade própria no instalador alternativo, ARP e SCM, exibir a AGPL e preservar drivers compartilhados ao gerenciar a fila do UniDesk |
| `.github/workflows/{flutter-build,flutter-nightly,flutter-tag}.yml` | Apontar os passos existentes aos executáveis compilados com os novos nomes. No fork, jobs de publicação por agenda ou tag ficam condicionados a execução manual |

## Executáveis e pendências

O [portátil](dist/windows/x64/UniDesk-Portable.exe), a [pasta Release](dist/windows/x64/Release) e o [manifesto SHA-256](dist/windows/x64/SHA256SUMS.txt) estão no checkout local. Para recompilar nesta máquina, carregue o ambiente da sessão e execute o build na raiz.

```powershell
. .\target\toolchain\ambiente.ps1
.\build-unidesk.ps1 -Portable
```

Os dois testes de configuração do crate integrado passaram em Release com as features da distribuição. Eles cobrem o formato da chave pública e a escolha do relay conforme o servidor de ID. A execução está registrada em [test-distribution-release.log](logs/test-distribution-release.log).

Falta homologar a autenticação com a chave configurada no hbbs de produção. Com dois clientes autorizados, devem ser ensaiados registro UDP, P2P, relay, criptografia de sessão, consentimento, senhas, teclado/mouse, transferência, área de transferência, áudio, chat e múltiplas sessões. Esta compilação usa o pacote básico do Windows. Os complementos opcionais de drivers e do modo de privacidade são descritos no guia de preparo. A VM Windows limpa também deve cobrir execução portátil, instalação com UAC, serviço após reiniciar, interface, coexistência, atualização manual e desinstalação. Os procedimentos e resultados esperados estão no [guia de homologação](README-UNIDESK.md#homologação-no-windows).
