# Claude Code para todos

O Claude Code vem configurado de fábrica para conversar com programadores. Ele responde em jargão e parte do princípio de que você sabe o que pedir: teste automatizado, controle de acesso, proteção contra injeção de SQL, backup antes de mexer no banco.

Quem não programa não sabe que essas coisas existem, então nunca pede. Este pacote resolve os dois lados do problema com dois arquivos de texto:

- **Estilo de comunicação** (`linguagem-simples.md`): o Claude passa a explicar em linguagem do dia a dia, sem jargão, dizendo o que mudou na prática e não que código mudou.
- **Diretrizes** (`plugins/fabrica-de-asas/rules/`): o Claude passa a seguir as boas práticas de engenharia sozinho, sem que você peça, como um engenheiro de software faria. Ele vira a sua equipe de desenvolvimento, e você é o chefe.

## Para quem é

Para quem usa o Claude Code para construir ou manter um sistema sem ser da área: dono de negócio, analista, profissional de outra área que aprendeu a pedir as coisas para a IA. Se você é programador, também funciona, mas as diretrizes foram escritas pensando em quem não sabe o que cobrar.

## Jeito mais fácil: o plugin

O plugin `fabrica-de-asas` instala tudo sozinho e mantém atualizado. Você não copia nem edita arquivo nenhum.

Por enquanto, o plugin existe só em português.

| O que ele traz | Na prática |
| --- | --- |
| **Preferências que se atualizam** | As diretrizes e o jeito de falar chegam e se renovam sem você mexer em nada |
| **Versões sem jargão** | O Claude salva as versões do seu projeto e manda a cópia para o GitHub sozinho, num passo só. "Salva" nunca coloca nada no ar, e "publica" faz o caminho inteiro sem pedir ok a cada etapa. Você só ouve falar em "versão". Também dá para pedir direto: `/fabrica-de-asas:versionamento-salvar`, `-sincronizar`, `-baixar` e `-fundir` |
| **Planejar antes de fazer** | Diga "vamos planejar" e o Claude investiga, faz perguntas em enquete, apresenta o plano e só começa depois do seu "pode fazer". É o modo plano do Claude Code, mas sem pedir permissão a cada ferramenta. Também dá para pedir direto: `/fabrica-de-asas:planejar` |
| **Especificação que se escreve sozinha** | Conforme você pede e combina as coisas, o Claude anota as regras do seu sistema numa especificação. Antes de cada mudança ele confere: se o pedido novo quebra algo já combinado, ele avisa e pergunta se é para mudar a regra |
| **Trava de segurança** | Comandos que apagariam versões ou mandariam senhas para a nuvem são bloqueados antes de rodar |
| **Você no controle** | Mude uma preferência, desligue todas, ou escolha se as atualizações chegam sozinhas, com pergunta, ou só quando você pedir |

Vai colocar um site ou sistema no ar? O complemento `fabrica-de-asas-no-ar` (do curso de publicação) acrescenta um ambiente de testes, a publicação em produção num pedido só, mostrando antes o que vai ao ar, e a lista do que conferir antes de abrir para o público.

### Como instalar

No Claude Code, digite:

```
/plugin install fabrica-de-asas --marketplace fabricadeasas/claude-plugins
```

Precisa do Claude Code 2.1.275 ou mais novo. Em versões anteriores, são dois comandos:

```
/plugin marketplace add fabricadeasas/claude-plugins
/plugin install fabrica-de-asas@fabricadeasas
```

Também dá para pedir para o próprio Claude: "Instale o plugin fabrica-de-asas do marketplace fabricadeasas/claude-plugins e ligue a atualização automática dele."

O catálogo dos plugins da Fábrica de Asas mora no repositório [claude-plugins](https://github.com/fabricadeasas/claude-plugins); este repositório guarda só o plugin.

As preferências passam a valer **a partir da segunda conversa**: na primeira, o plugin só as coloca no lugar.

Requisito: Git instalado. No Windows, o plugin usa o Git Bash, que vem junto com o Git.

### Atualização automática

O Claude Code vem com a atualização automática desligada para plugins que não são da Anthropic. Para receber as novidades sozinho, ligue uma vez: peça ao Claude "ligue a atualização automática do plugin da Fábrica de Asas", ou use `/plugin` → Marketplaces → fabricadeasas → Enable auto-update.

### Ajustar ou desligar

Converse com o Claude, sem decorar comando:

- "Quero mudar uma preferência da Fábrica de Asas": ele grava a mudança no seu `CLAUDE.md`, que sempre vale mais que o padrão do plugin.
- "Desliga a regra 10": cada regra é um arquivo com número na frente (`10-como-conversar.md`), e a regra desligada não volta nas atualizações. Se uma versão nova do plugin mudar uma regra que você desligou, o Claude avisa e mostra o que mudou, para você decidir se religa.
- "Desliga as preferências da Fábrica de Asas": passam a valer só as suas.
- "Libera o `.env.production` deste projeto" ou "desliga a trava de arquivos `.env`": a trava do git aceita uma exceção para um arquivo de um projeto, ou pode ter cada parte desligada (versões na nuvem, trabalho não salvo, senhas), ou ser desligada inteira. Vale na hora.
- "Me pergunta antes de atualizar as preferências" ou "só atualiza quando eu pedir".

### Como funciona por dentro

```
plugins/fabrica-de-asas/rules/            as preferências, em arquivos curtos por assunto
plugins/fabrica-de-asas/skills/           versionamento-*, controle das preferências
plugins/fabrica-de-asas/hooks/hooks.json  gatilhos: início de conversa e trava do git
plugins/fabrica-de-asas/scripts/          o que os gatilhos executam
plugins/fabrica-de-asas/tests/            testes da trava do git e das preferências
```

Testes: `bash plugins/fabrica-de-asas/tests/guard-git.test.sh` e `bash plugins/fabrica-de-asas/tests/preferences.test.sh`.

A trava do git olha o projeto que cada comando realmente mexe (`git -C`, `cd` e `Set-Location` antes do comando), não a pasta da conversa. Texto dentro de aspas ou que só vai para um arquivo (heredoc) não conta como comando.

No começo de cada conversa, o plugin copia as preferências para `~/.claude/rules/fabrica-de-asas/`, pasta que o Claude Code lê sozinho e sem limite de tamanho. As suas escolhas (ligado ou desligado, modo de atualização, regras desligadas, partes da trava do git desligadas e arquivos liberados) ficam guardadas na pasta de dados do plugin, que sobrevive às atualizações.

## Instalação manual (sem plugin)

```
plugins/fabrica-de-asas/rules/   diretrizes de engenharia, um arquivo por assunto
pt-BR/linguagem-simples.md       estilo de comunicação
```

As diretrizes existem num lugar só, a pasta `rules`: o plugin e a instalação manual usam os mesmos arquivos. Do jeito manual, as atualizações não chegam sozinhas, e as skills (versões, planejar, preferências) ficam de fora.

Tudo vai para a sua pasta pessoal do Claude, e por isso valem para todos os seus projetos. `~` é a sua pasta de usuário:

| Sistema | Pasta |
| --- | --- |
| Windows | `C:\Users\seu-nome\.claude\` |
| Mac | `/Users/seu-nome/.claude/` |
| Linux | `/home/seu-nome/.claude/` |

Se a pasta `.claude` não existir, crie.

### 1. Estilo de comunicação

Copie `linguagem-simples.md` para `~/.claude/output-styles/` (crie a pasta se precisar). Depois abra `~/.claude/settings.json` e aponte para o estilo pelo nome que está no campo `name` do arquivo:

```json
{
  "outputStyle": "Linguagem simples"
}
```

Vale a partir da próxima sessão (ou depois de `/clear`).

### 2. Diretrizes

Copie os arquivos de `plugins/fabrica-de-asas/rules/` para `~/.claude/rules/fabrica-de-asas/` (crie a pasta se precisar), **menos** o `00-sobre-estas-preferencias.md`: ele só serve para o plugin e, sem o plugin, manda o Claude ignorar a pasta. O Claude Code lê essa pasta sozinho em toda conversa.

Para mudar uma regra, não edite esses arquivos: escreva a sua exceção no seu `~/.claude/CLAUDE.md`, que vale mais. Assim a versão nova das regras pode ser copiada por cima sem perder o que é seu.

## A armadilha que quase todo mundo cai

Por padrão, um estilo de resposta customizado apaga as instruções de engenharia de software do Claude Code (revisar o próprio trabalho, cuidar do escopo da mudança, verificar o que fez). Ou seja: ele passa a falar bonito e a programar pior.

A linha `keep-coding-instructions: true` no cabeçalho do estilo é o que evita isso. Ela mantém a competência técnica intacta e muda só o jeito de falar. Se você adaptar o arquivo, não tire essa linha.

## O que isto não garante

Isto é orientação, não trava. Aumenta muito a chance de o padrão aparecer, mas não é garantia determinística: em conversa muito longa, ou depois de uma compactação de contexto, alguma regra pode escapar. Para o que precisa ser garantido de verdade, existem os hooks do Claude Code, que rodam fora do modelo.

E o aviso mais importante: isto eleva o piso, não substitui você. Ter os arquivos não é motivo para parar de perguntar ou aceitar tudo sem ler. Se não entendeu uma decisão, peça para explicarem de novo.

## Documentos vivos

Estes arquivos vão continuar sendo ajustados conforme a prática mostrar o que funciona: regra que o Claude ignora sai, regra que faltava entra, redação confusa é reescrita. Acompanhe o repositório para receber as versões novas. Se você adaptou o texto para o seu caso, guarde as suas mudanças separadas, assim fica fácil reaplicá-las por cima da versão nova.

## Sobre

Criado por [Guilherme Almeida Girardi](https://github.com/ggirardi1) como parte do curso Superpoderes com IA, da [Fábrica de Asas](https://fabricadeasas.com.br). Licença MIT.
