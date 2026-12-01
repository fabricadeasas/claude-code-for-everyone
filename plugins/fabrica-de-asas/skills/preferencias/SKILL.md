---
name: preferencias
description: Controla as preferências da Fábrica de Asas que o plugin instala. Use quando a pessoa quiser ver, mudar, desligar ou religar as preferências da Fábrica de Asas, desligar ou religar uma regra pelo número ("desliga a regra 10"), desligar, religar ou abrir uma exceção na trava do git (por exemplo, liberar um arquivo .env que ela guarda de propósito), escolher como recebe as atualizações (automática, perguntar antes, só quando pedir), trazer ou recusar uma atualização, ver o que mudou numa atualização, ligar a atualização automática do plugin ou remover o plugin. Use também quando o começo da conversa avisar que há uma atualização das preferências.
---

# Preferências da Fábrica de Asas

O plugin guarda as preferências em `~/.claude/rules/fabrica-de-asas/`, uma pasta que o Claude Code lê sozinho no começo de cada conversa. Tudo que muda aqui vale **a partir da próxima conversa**; diga isso à pessoa sempre que mudar algo. A exceção é a trava do git (comandos `guard`), que muda na hora.

Todos os comandos abaixo usam o mesmo script. Rode com a ferramenta Bash, exatamente assim, trocando só o final:

```bash
CLAUDE_PLUGIN_DATA="${CLAUDE_PLUGIN_DATA}" bash "${CLAUDE_PLUGIN_ROOT}/scripts/preferences.sh" status
```

| Final do comando | Para que serve |
| --- | --- |
| `status` | Mostra se está ligado, o modo de atualização e se há versão nova |
| `diff` | Mostra o que muda entre a versão instalada e a nova |
| `apply` | Traz a versão nova agora |
| `decline` | Não perguntar mais sobre esta versão nova (pergunta de novo na próxima) |
| `on` / `off` | Liga ou desliga todas as preferências da Fábrica de Asas |
| `updates auto` | Atualiza sozinho e avisa (padrão) |
| `updates ask` | Pergunta antes de atualizar |
| `updates manual` | Só atualiza quando a pessoa pedir |
| `rules` | Lista as regras com o número de cada uma e se está ligada ou desligada |
| `disable 10 50` | Desliga as regras de número 10 e 50 inteiras (o número é o começo do nome do arquivo) |
| `enable 10` | Religa a regra 10 |
| `disabled-ack` | Marca como avisada a mudança numa regra desligada, para não avisar de novo |
| `guard` | Mostra quais partes da trava do git estão ligadas e quais arquivos foram liberados |
| `guard off` / `guard on` | Desliga ou religa a trava do git inteira |
| `guard off secrets` / `guard on secrets` | Desliga ou religa só a parte que impede guardar arquivos `.env` (senhas e chaves) nas versões |
| `guard off discard` / `guard on discard` | Desliga ou religa só a parte que impede jogar fora trabalho que ainda não virou versão |
| `guard off force-push` / `guard on force-push` | Desliga ou religa só a parte que impede reescrever ou apagar versões que já estão na nuvem |
| `guard allow .env.production` | Libera só esse arquivo, só neste projeto, para ir nas versões; o resto da trava continua valendo |
| `guard disallow .env.production` | Volta a bloquear o arquivo liberado |

O script responde em linhas técnicas (`state=update-available`). Não mostre isso: traduza em uma frase.

## Quando há uma atualização e a pessoa pediu para ser consultada
1. Pergunte em uma frase se ela quer trazer as novidades agora e ofereça mostrar o que mudou.
2. Se ela quiser ver: rode `diff` e resuma as mudanças em poucas linhas, em linguagem simples (o que você passa a fazer diferente), sem colar o diff.
3. Sim: `apply`. Não: `decline`.

## Desligar uma regra inteira
Cada regra é um arquivo com um número na frente (`10-como-conversar.md` é a regra 10). Quando a pessoa não quer uma regra inteira:
1. Rode `rules` e mostre, em linguagem simples, o número e o assunto de cada regra.
2. Confirme em uma frase qual ela quer desligar e o que deixa de valer. Se ela só quer mudar uma parte, use "Mudar uma preferência específica" abaixo.
3. Rode `disable <número>`. A regra sai da pasta e continua fora nas próximas atualizações.
4. Conte que vale a partir da próxima conversa. Para voltar: `enable <número>`.

A regra 00 explica a própria pasta e não desliga; para tirar tudo, use `off`.

### Quando o plugin muda uma regra desligada
O começo da conversa avisa. Na primeira resposta, diga em uma frase qual regra mudou e ofereça mostrar. Se ela quiser ver, rode `diff` e resuma só a parte da regra desligada (o que ela passaria a fazer se religasse), sem colar o diff. Depois rode `disabled-ack`, para não avisar de novo. Se ela quiser religar, `enable <número>`.

## A trava do git
O plugin bloqueia três tipos de comando do git, antes de rodarem: apagar ou reescrever versões que já estão na nuvem (`force-push`), jogar fora trabalho que ainda não virou versão (`discard`) e guardar arquivos `.env`, que costumam ter senhas e chaves, nas versões (`secrets`). Diferente das regras, mudar a trava vale **na hora**, sem esperar a próxima conversa.

Quando a trava atrapalha:
1. Entenda o que foi bloqueado e por quê. Quase sempre o caminho certo é o que a mensagem do bloqueio sugere, não desligar.
2. Se é um arquivo `.env` que a pessoa guarda nas versões de propósito (por exemplo, um `.env.production` só com valores públicos), prefira `guard allow <arquivo>`, rodado na pasta do projeto. Libera só aquele arquivo, só naquele projeto. Antes, confirme com a pessoa que o arquivo não tem senha nem chave.
3. Só se ela quiser desligar uma parte inteira, explique em uma frase o que deixa de ser protegido em **todos** os projetos dela e, com o ok, rode `guard off <parte>`. Para a trava inteira, `guard off`.
4. Para voltar: `guard on <parte>`, ou `guard on` para religar tudo. Para bloquear de novo um arquivo liberado: `guard disallow <arquivo>`.

Nunca desligue a trava nem libere um arquivo por conta própria para contornar um bloqueio: a decisão é da pessoa.

## Mudar uma preferência específica
As preferências da Fábrica de Asas são o padrão; o CLAUDE.md da pessoa vale mais. Para mudar só uma parte de uma regra, não edite a pasta do plugin (a atualização apaga): escreva a mudança no CLAUDE.md pessoal dela.
1. Entenda o que ela quer mudar e confirme em uma frase.
2. Abra `~/.claude/CLAUDE.md` (crie se não existir) e acrescente ou atualize a seção `## Minhas mudanças nas preferências da Fábrica de Asas`, com uma linha por mudança, clara o bastante para valer sozinha. Exemplo: `- Não precisa usar Tailwind; uso Bootstrap nos meus projetos.`
3. Não apague nada que já estava no CLAUDE.md dela.
4. Conte o que ficou escrito e que vale a partir da próxima conversa.

Se a mudança valer só para um projeto, escreva no CLAUDE.md da pasta do projeto em vez do pessoal.

## Desligar tudo e usar só as próprias preferências
Rode `off`. A pasta some e passam a valer só os CLAUDE.md da pessoa. As skills do plugin (versionamento) continuam disponíveis; para tirar tudo, veja "Remover o plugin". Para voltar: `on`.

## Atualização do plugin
As novidades da Fábrica de Asas chegam quando o próprio plugin se atualiza. Para marketplaces que não são da Anthropic, isso vem **desligado** de fábrica, então confira:
1. Leia `~/.claude/settings.json` e procure `extraKnownMarketplaces` → `fabricadeasas` → `autoUpdate`.
2. Se não estiver `true`, ofereça ligar. Com o ok, acrescente `"autoUpdate": true` dentro da entrada `fabricadeasas` que já existe, sem mexer no resto do arquivo. Se a entrada não existir, crie:
   ```json
   "extraKnownMarketplaces": {
     "fabricadeasas": {
       "source": { "source": "github", "repo": "fabricadeasas/claude-plugins" },
       "autoUpdate": true
     }
   }
   ```
3. Confira que o arquivo continua sendo um JSON válido depois da edição.

Pelo terminal do Claude Code também dá: `/plugin` → Marketplaces → fabricadeasas → Enable auto-update.

## Remover o plugin
1. Rode `off` primeiro, para a pasta de preferências sair junto.
2. Depois: `claude plugin uninstall fabrica-de-asas@fabricadeasas` (ou `/plugin` → Installed → fabrica-de-asas → Uninstall).

## Se algo não funcionar
- O script precisa do Git instalado (no Windows ele usa o Git Bash). Se `bash` não for encontrado, ajude a instalar o Git (`winget install --id Git.Git`).
- Se o `status` disser `edited_by_hand=yes`, alguém mexeu na pasta de preferências. Explique que a próxima atualização desfaz isso e ofereça passar a mudança para o CLAUDE.md dela.
