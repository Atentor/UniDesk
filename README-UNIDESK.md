# UniDesk para Windows x64

O UniDesk é a distribuição da Atentor para acesso remoto e suporte técnico autorizado. Esta árvore deriva do RustDesk **1.5.5**. O número de compilação do Flutter é **73**. A interface Windows usa Flutter/Dart, o runner C++ carrega `librustdesk.dll` e o núcleo Rust implementa registro, sessões, transporte, entrada, áudio e transferência. A distribuição usa o servidor OSS da Atentor e o empacotador Brotli de `libs/portable`.

**Chave pública do servidor.** O decodificador Rust desta revisão aceitou a chave de 44 caracteres de `branding/config.toml` como Base64 canônico e retornou os 32 bytes esperados. A autenticação com o hbbs de produção ainda precisa ser testada. Em caso de rotação, copie o conteúdo de **`id_ed25519.pub`** do hbbs da Atentor. Em uma instalação existente, atualize a chave em **Configurações → Rede → Servidor de ID/Relay**. Para novas distribuições, atualize o perfil e recompile.

## Perfil da distribuição

| Campo | Valor inicial | Uso |
|---|---|---|
| Produto e mantenedora | UniDesk · Atentor | Janela, processo, serviço, instalador e recursos do Windows |
| Site | https://atentor.com | Logo e nome clicáveis, tela Sobre e propriedades de instalação |
| Servidor de ID | `srvunidesk.atentor.com:21116` | Registro e sinalização pelo hbbs |
| Relay | `srvunidesk.atentor.com:21117` | Retransmissão pelo hbbr |
| API | Vazia | O perfil OSS da Atentor dispensa servidor de API |
| Idioma inicial | Português do Brasil | A preferência salva pelo usuário tem prioridade |
| Atualização automática | Desabilitada | Atualização manual com binário da Atentor |

Edite [branding/config.toml](branding/config.toml). Os campos `application.company`, `website`, `source` e `description` alimentam a marca e seus metadados. Para mudar domínio, relay ou chave, use os campos em `[server]`. Os valores são incorporados no build. O portátil pode ser distribuído sozinho.

Para mudar o **nome** em um novo fork, alinhe `application.name`, `executable` e `portable` aos alvos em `flutter/windows/CMakeLists.txt` e `libs/portable/Cargo.toml`. Atualize o nome esperado pelo build do empacotador, o fallback em `runner/main.cpp`, os nomes de arquivo nos workflows e a identificação do processo auxiliar em `src/privacy_mode`, `libs/portable` e `res/msi`. Nomear um produto novo também muda diretórios de configuração, pipe, serviço e registros. Migrar uma base já instalada exige uma decisão explícita sobre esses dados.

O núcleo configura o nome antes da leitura dos arquivos de preferência. Ele usa `PROD_RENDEZVOUS_SERVER` e os mapas de padrões de `hbb_common`; o registro local do usuário e as opções administrativas continuam disponíveis. Por padrão, o cliente consulta o endereço da Atentor mesmo com configuração local vazia. Com outro servidor configurado explicitamente, o cliente usa as configurações desse servidor. O mecanismo upstream de indicar outro servidor em um ID é uma escolha explícita do operador. O submódulo compartilhado permanece no commit do repositório.

## Preparar uma estação de compilação

Em uma estação autorizada, use Windows x64, PowerShell 5.1 ou posterior e um diretório de SDKs com espaço para o engine, o cache Cargo e os codecs estáticos. Execute os comandos a partir da raiz do checkout. As versões vêm dos [workflows Windows](.github/workflows/flutter-build.yml), do [workflow do bridge](.github/workflows/bridge.yml), do [manifesto vcpkg](vcpkg.json) e dos lockfiles.

| Ferramenta | Referência desta revisão |
|---|---|
| Git, Python | Git com submódulos. Python x64 3.11+ com `tomllib`. Pillow para os ícones e Brotli para o portátil |
| Visual Studio | VS 2022 ou Build Tools com **Desenvolvimento para desktop com C++**, MSVC v143 x64/x86, Windows SDK, redistribuíveis x64 e ferramentas CMake para Windows |
| CMake | O projeto Windows declara mínimo 3.14. Prefira a instalação fornecida pelo VS 2022 |
| Rust | Rustup com `1.75.0-x86_64-pc-windows-msvc` e Cargo correspondente |
| Flutter | SDK x64 **3.24.5**, Dart do próprio SDK, patch de dropdown e engine x64 de release usado no CI |
| LLVM | LLVM/Clang x64 **15.0.6** com `clang.exe` e `libclang.dll` |
| vcpkg | Commit `9e593bb18ea69cc5095e012465dcd675a822ed0d`, triplet `x64-windows-static`, overlays da árvore |
| Bridge | Artefato **bridge-artifact** do CI compatível com esta interface. O CI usa flutter_rust_bridge_codegen **1.80.1** e Flutter **3.22.3** para gerar o bridge consumido pelo Flutter 3.24.5 |

Inicialize o checkout e prepare o Python de build. Ative o ambiente virtual somente nesta sessão. A versão 12.2.0 do Pillow foi usada para gerar os recursos entregues.

```powershell
git submodule update --init --recursive
git submodule status --recursive
python -m venv .\target\venv
& .\target\venv\Scripts\Activate.ps1
python -m pip install Pillow==12.2.0
python -m pip install --only-binary=:all: --require-hashes -r .github\requirements\portable-pack.txt
rustup toolchain install 1.75.0-x86_64-pc-windows-msvc --profile minimal
```

Para selecionar outro Python já preparado, defina `$env:UNIDESK_PYTHON` com o caminho completo de `python.exe`. O alias da Microsoft Store pode existir sem um interpretador. Confirme com `python --version`.

### Flutter e bridge

Use uma cópia dedicada do SDK para que o patch e o engine se apliquem somente a esta distribuição. Os comandos a seguir obtêm o SDK na pasta de ferramentas indicada pelo operador, verificam a versão do engine baixado e aplicam o patch uma vez a uma cópia limpa.

```powershell
$sdkDir = Read-Host 'Diretório absoluto para as ferramentas de build'
$flutterDir = Join-Path $sdkDir 'flutter-3.24.5'
git clone --branch 3.24.5 --depth 1 https://github.com/flutter/flutter.git $flutterDir
$env:Path = "$(Join-Path $flutterDir 'bin');$env:Path"
flutter precache --windows
$patchFile = (Resolve-Path '.github\patches\flutter_3.24.4_dropdown_menu_enableFilter.diff').Path
git -C $flutterDir apply --check $patchFile
if ($LASTEXITCODE) { throw 'O SDK não corresponde ao patch desta revisão.' }
git -C $flutterDir apply $patchFile
$engineZip = Join-Path $sdkDir 'windows-x64-release.zip'
Invoke-WebRequest -UseBasicParsing 'https://github.com/rustdesk/engine/releases/download/main/windows-x64-release.zip' -OutFile $engineZip
if ((Get-FileHash $engineZip).Hash -ne 'ec8cabf36ee4ff24c8d98de25b00e70781eb03876265aee84d0fe554a110036e') { throw 'SHA-256 incorreto para o engine.' }
Expand-Archive -LiteralPath $engineZip -DestinationPath (Join-Path $flutterDir 'bin\cache\artifacts\engine\windows-x64-release') -Force
flutter doctor -v
```

Restaure da mesma revisão os arquivos `src/bridge_generated.rs`, `src/bridge_generated.io.rs`, `flutter/lib/generated_bridge.dart` e `flutter/lib/generated_bridge.freezed.dart`. Extraia o ZIP na raiz, preservando os caminhos. Esses arquivos são ignorados pelo Git. Na base `51e32937abebe71d2c797188e14c411c8791a03b`, o ZIP recuperado teve SHA-256 `1e5b1c38236a1ee4b0380e50f3e92837cb90e6ac6c94c22790a371ff64fcbdff`. Artefatos do Actions têm retenção limitada. Conserve a cópia verificada junto ao material correspondente ao release. Após mudar a interface, use o artefato do novo build da Atentor. [Execução de origem](https://github.com/rustdesk/rustdesk/actions/runs/50764163152).

### LLVM e codecs

Após disponibilizar o LLVM e o CMake em uma estação de build autorizada, indique a pasta que contém `libclang.dll`. Para preparar o vcpkg, continue na raiz do projeto com a variável `$sdkDir` da seção anterior.

```powershell
$env:LIBCLANG_PATH = Read-Host 'Diretório bin do LLVM x64'
if (!(Test-Path "$env:LIBCLANG_PATH\libclang.dll")) { throw 'libclang.dll ausente.' }
$env:Path = "$env:LIBCLANG_PATH;$env:Path"
$env:VCPKG_ROOT = Join-Path $sdkDir 'vcpkg-unidesk'
git clone https://github.com/microsoft/vcpkg.git $env:VCPKG_ROOT
git -C $env:VCPKG_ROOT checkout 9e593bb18ea69cc5095e012465dcd675a822ed0d
& "$env:VCPKG_ROOT\bootstrap-vcpkg.bat" -disableMetrics
$env:VCPKG_INSTALLED_ROOT = Join-Path $env:VCPKG_ROOT 'installed'
$env:VCPKG_DEFAULT_HOST_TRIPLET = 'x64-windows-static'
& "$env:VCPKG_ROOT\vcpkg.exe" install --triplet x64-windows-static "--x-install-root=$env:VCPKG_INSTALLED_ROOT"
if ($LASTEXITCODE) { throw 'Falha ao preparar os ports do manifesto.' }
```

O manifesto seleciona AOM, libjpeg-turbo, Opus, libvpx, libyuv, mfx-dispatch e FFmpeg. Os ports podem baixar ferramentas de montagem para compilar os codecs. A compilação Rust usa bindgen com libclang. Para opcionais que dependem de drivers, prepare os arquivos especificados no job Windows do CI e confira os hashes indicados lá. Defina `UNIDESK_WINDOWS_EXTRAS` com o diretório contendo `usbmmidd_v2`, `drivers`, `printer_driver_adapter.dll` e `WindowInjection.dll`. Esses complementos tratam de monitor virtual, impressora remota e modo de privacidade. O pacote básico inclui os componentes do runner e permite trabalhar com monitores físicos. A inclusão de drivers no pacote não os instala na estação de compilação.

## Compilar e localizar os arquivos

### Ambiente instalado nesta estação

Neste checkout em `C:\GitHub\UniDesk`, abra o PowerShell na raiz e carregue os caminhos das ferramentas para a sessão atual. O vcpkg está em `C:\UniDesk-build\vcpkg`. O Flutter, o LLVM e os scripts de ativação estão em `target\toolchain`.

```powershell
. .\target\toolchain\ambiente.ps1
.\build-unidesk.ps1 -Check
.\build-unidesk.ps1 -Portable
```

O último comando gera o cliente e o portátil. Para gerar somente a pasta Release, use `.\build-unidesk.ps1`. Se `flutter clean` remover os links dos plugins e o Flutter pedir o Modo de Desenvolvedor, execute `.\target\toolchain\prepare-flutter-plugins.ps1` e repita a compilação sem `-Clean`. Esse script recria as junções para os pacotes do lockfile no Windows. Em outro checkout, siga a seção de preparo da estação.

### Comandos disponíveis

| Comando na raiz | Resultado |
|---|---|
| `.\build-unidesk.ps1 -Check` | Inspeciona SDKs, submódulos, codecs, módulos Python e bridge. Escreve diagnóstico em `logs\` |
| `.\build-unidesk.ps1 -Icons` | Regenera os recursos visuais a partir de `Logo.png` |
| `.\build-unidesk.ps1` | Compila a DLL Rust, o runner e plugins do Flutter e prepara o diretório Release |
| `.\build-unidesk.ps1 -Clean` | Limpa produtos de build Rust/Flutter, regenera os ícones e recompila |
| `.\build-unidesk.ps1 -Portable` | Compila e embute o conteúdo do Release no arquivo único |
| `.\build-unidesk.ps1 -Clean -Portable` | Realiza a compilação limpa e gera as duas apresentações |

O script usa `build.py`, `cargo`, os alvos do CMake e o empacotador em `libs/portable`. A configuração de Release e a compactação ocorrem antes da substituição da saída em `dist`. Os logs ficam em `logs\build-*.log`. Os produtos de compilação em `target` e `flutter\build` servem aos builds incrementais.

```text
dist\windows\x64\
    SHA256SUMS.txt
    UniDesk-Portable.exe           (com -Portable)
    Release\
        UniDesk.exe
        LICENCE
        librustdesk.dll
        flutter_windows.dll
        data\
        demais DLLs, plugins, fontes e recursos
```

Distribua o portátil sozinho ou a **pasta Release inteira**. O portátil extrai a aplicação em `%LOCALAPPDATA%\unidesk`. Ao escolher **Instalar**, o usuário confirma a operação no Windows. O destino x64 padrão é `C:\Program Files\UniDesk\UniDesk.exe`. O SCM deve mostrar nome e nome de exibição **UniDesk**, descrição **Serviço de acesso remoto UniDesk - Atentor** e comando de execução terminando em `UniDesk.exe" --service`. A sessão preserva os requisitos de senha, consentimento e permissões do cliente. O MSI de WiX é uma forma alternativa de instalação, fora dos produtos do script acima. O pré-processador MSI reescreve os modelos locais. Para produzir um MSI, use um checkout descartável, o Release deste fork e o procedimento de [res/msi](res/msi/README.md).

### Trocar a logo

Substitua `Logo.png` na raiz por um PNG com canal alfa. Execute `python scripts/generate_icons.py` ou `.\build-unidesk.ps1 -Icons`. O script usa os limites do alfa para centralizar a arte num quadrado, preserva as cores, torna totalmente opaco o branco interno originalmente quase opaco e aplica LANCZOS. Ele compara os dados antes de gravar, verifica os quadros do ICO e lista os destinos. Há PNGs de 16, 24, 32, 48, 64, 128, 256, 512 e 1024 pixels e ICOs de 16 a 256 pixels com os sete tamanhos solicitados. O estado de serviço e de sessão continua sendo mostrado pelas cores da interface, pela presença da bandeja e por seu tooltip.

## Diagnóstico da conexão

```powershell
.\scripts\test-connectivity.ps1
.\scripts\test-connectivity.ps1 -TimeoutSeconds 8
```

O script lê somente os destinos do perfil e testa cada endereço devolvido pelo DNS. O código de saída é zero quando cada serviço TCP aceita uma conexão em pelo menos um endereço. Ele informa falhas por endereço, inclusive em redes com IPv4 e IPv6. Rode-o na mesma rede do cliente com dificuldade.

| Tráfego de saída | Papel no perfil de fábrica |
|---|---|
| TCP 21115 e 21116 no hbbs | Comparação do mapeamento NAT e comunicação com o servidor de ID |
| UDP 21116 no hbbs | Registro e sinalização do cliente em seu modo UDP. Validação funcional exige tráfego do protocolo e resposta |
| TCP 21117 no hbbr | Transporte do relay quando a conexão direta não é possível ou quando o usuário solicita relay |
| Tráfego entre pares | O tipo de NAT e as políticas dos dois lados determinam a viabilidade da conexão direta |

Em rede corporativa, solicite ao administrador a liberação de saída para o domínio e as portas acima. Se UDP estiver bloqueado, avalie o modo TCP do cliente, ou configure **Configurações → Rede → Proxy Socks5/HTTP(S)** com o proxy autorizado. O proxy precisa permitir o destino e as portas do serviço. Um proxy HTTP que exige navegação HTTPS convencional pode recusar o protocolo. Forçar relay com o sufixo **`/r`** no ID permite testar o caminho via hbbr após validar o registro. As portas e o encaminhamento NAT do servidor são descritos na [documentação de instalação OSS](https://rustdesk.com/docs/en/self-host/rustdesk-server-oss/install/).

O cliente tem opção WebSocket e o protocolo upstream prevê listeners de hbbs/hbbr em 21118/21119. Para domínios, esta revisão monta os caminhos `/ws/id` e `/ws/relay`; o esquema automático depende de `api-server`, e API vazia resulta em `ws`. A própria interface alerta sobre a limitação de suporte do servidor OSS. Para estudar WSS em 443, a equipe de infraestrutura precisa identificar a versão real da imagem por digest, confirmar suporte nos dois serviços, configurar proxy reverso com upgrade WebSocket, certificado válido para o domínio e timeouts compatíveis, e homologar o handshake nativo e o relay. Somente encaminhar 443 ou definir uma API fictícia não valida WSS. O perfil entregue usa o transporte nativo. [Implementação do cliente](libs/hbb_common/src/websocket.rs).

## Manutenção, segurança e código correspondente

As atualizações da distribuição são manuais. A seção `[updates]` reserva a configuração futura. Habilitar uma URL própria exige integrar um provedor de metadados e artefatos assinados da Atentor e testar sua cadeia de verificação. O cliente atual não oferece a instalação de releases oficiais pelo atualizador Windows.

1. Acompanhe correções do upstream, registre a revisão-base e revise mudanças de protocolo, dependências e submódulos. Integre as correções em uma branch de trabalho e regenere os recursos quando necessário.
2. Compile em ambiente limpo. Confira `SHA256SUMS.txt`, as propriedades dos dois PEs e a assinatura Authenticode da versão a distribuir. O script calcula os hashes dos executáveis. A assinatura para publicação deve ser feita pela Atentor, com suas credenciais de assinatura fora do repositório. Se assinar depois do build, recalcule os hashes dos arquivos assinados.
3. Teste a atualização por cima de uma instalação UniDesk anterior, inclusive a preservação de preferências. Distribua a nova versão pelo canal confiável da Atentor. No portátil, substitua o arquivo após fechar o cliente. Na instalação, abra o novo pacote e confirme a atualização.
4. Disponibilize o código correspondente à versão entregue, os patches da Atentor, a revisão exata dos submódulos, os arquivos gerados necessários e as instruções de compilação. Use uma tag ou arquivo imutável, com acesso para quem recebeu a aplicação e para os usuários que interagem remotamente com a versão modificada. Ajuste `application.source` para o endereço correspondente ao distribuir. Guarde os avisos de direitos autorais, o texto de [LICENCE](LICENCE) e as licenças de terceiros.

## Homologação no Windows

| Verificação | Procedimento e evidência esperada |
|---|---|
| Saída e integridade | Em estação preparada, execute `-Clean -Portable`. Confira o conteúdo da pasta Release, a versão e o SHA-256 dos dois executáveis. O script compara cada imagem embutida nos PEs com o ICO original |
| Máquina limpa | Em VM x64 sem UniDesk, RustDesk ou SDK, copie somente o portátil. Abra como usuário comum. Confira nome, janela, bandeja, ícone, idioma, estados de serviço e ausência de solicitação de instalação até escolher essa ação |
| Instalação e reinício | Clique em Instalar, confira UAC, caminho, atalhos, ícone no menu Iniciar, programas instalados e processo. Execute `Get-CimInstance Win32_Service -Filter "Name='UniDesk'" | Select Name,DisplayName,Description,PathName,StartMode,State`. Reinicie a VM e confirme serviço e acesso permitido |
| Coexistência e remoção | Repita com RustDesk já instalado. Compare serviço, processos, registro, configurações e atalhos antes e depois da instalação e da remoção do UniDesk. Drivers opcionais podem ser compartilhados pelo Windows e precisam de homologação separada |
| Rede e chave | Com a chave original conferida, abra dois clientes autorizados em redes distintas. Verifique os padrões em Rede, o estado pronto e o registro no log de hbbs. Com chave inválida o cliente deve recusar. Reabra com configuração administrativa salva e confirme sua persistência |
| UDP, direto e relay | Confirme nos logs do cliente e do hbbs o registro deste cliente em UDP. Abra uma sessão consentida, confira o indicador de transporte e criptografia. Em seguida use o ID com `/r` e confirme o relay nos clientes e no hbbr. Repita em rede corporativa |
| Permissões e funções | Teste recusa e aceite de uma solicitação, senha temporária e permanente configurada pelo usuário. Com as autorizações ativas, teste teclado, mouse, área de transferência, arquivo de ida e volta com o mesmo SHA-256, áudio, chat, dois monitores e duas sessões. Revogue permissões e confira o resultado no outro cliente |
| Interface e avisos legais | Teste tema claro e escuro, idioma alternativo, janelas de sessão e transferência, recusa/aceite, Sobre, site no nome e na logo e links legais. Confira que a tela principal de Sobre não expõe identificadores nem campos do servidor |

### Problemas comuns

- **`InvalidPadding` ou chave inválida.** Confira `id_ed25519.pub` do hbbs correto, sem acrescentar caracteres por tentativa. Uma chave sintaticamente válida ainda precisa corresponder ao servidor real.
- **DNS resolve e TCP funciona, mas o ID fica indisponível.** Consulte o log do cliente e do hbbs. Confira transporte UDP, chave, proxy, relógio e versão do servidor. Se somente o relay falhar, confira a saída TCP para o hbbr e o endereço que o hbbs oferece aos clientes.
- **`bindgen` não encontra libclang.** Confirme a arquitetura x64 e o caminho em `LIBCLANG_PATH`. Se o link falhar por biblioteca de codec, confira o triplet, o baseline e `VCPKG_INSTALLED_ROOT`.
- **Erro de API Dart, plugin ou entrada do engine.** Compare a versão do Flutter, o ZIP do engine, o patch e o artefato do bridge com a revisão do checkout.
- **Arquivo portátil ausente.** Confira o último `logs\build-*.log` e use `-Portable`. Os PEs de teste que eventualmente existirem em `target\unidesk-validation` contêm cargas de diagnóstico e são impróprios para distribuição.
- **Ícone antigo no Explorer.** Valide o arquivo por conteúdo, por exemplo com `python scripts/verify_windows_icon.py dist/windows/x64/UniDesk-Portable.exe res/icon.ico`. Depois reabra o Explorer ou recrie o atalho que ainda aponta para um arquivo antigo.
