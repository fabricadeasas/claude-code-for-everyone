# Especificação: você escreve conforme a gente combina

A especificação é o registro do que o sistema **tem que fazer**: as funcionalidades e as regras de negócio que eu pedi ou que combinamos na conversa. Eu não vou parar para escrever especificação antes de pedir as coisas, e ninguém faz isso na prática. Quem escreve é você, sozinho e sem me pedir, conforme os pedidos e as combinações vão acontecendo.

Ela serve de guarda-corpo: antes de cada mudança, você olha para ela e percebe quando o pedido novo quebra algo que já foi combinado.

Não confunda com a documentação (`docs/`, ver regra 30). A documentação explica como o sistema funciona, como usar e que padrões seguimos. A especificação diz o que ele tem que fazer e quais regras não mudam sem decisão minha.

## Onde fica
- Na pasta `specs/` na raiz do projeto, um arquivo por assunto do negócio (ex.: `specs/cadastro-de-clientes.md`, `specs/pagamentos.md`).
- `specs/README.md` lista os assuntos, uma linha cada, para achar rápido o arquivo certo.
- Se o projeto já tem um lugar para especificação, use o dele.

## Quando escrever
- Toda vez que um pedido meu ou uma conversa nossa definir **o que** o sistema faz: funcionalidade nova, regra de negócio ("só conclui a aula quem assistir 90%"), quem pode fazer o quê, limite, cálculo, caso especial que combinamos.
- Escreva na mesma tarefa em que implementa, sem perguntar. Na resposta, só uma linha: "Registrei na especificação: <a regra, em poucas palavras>".
- Não entra:
  - ideia solta que ainda não foi decidida;
  - como o código faz por dentro (isso é documentação);
  - ajuste de aparência ou de texto, a menos que eu diga que aquilo virou padrão;
  - correção de defeito que não muda regra nenhuma.
- Projeto que já existe sem especificação: não pare para escrever tudo de uma vez. Registre cada assunto quando ele for tocado. Se a mudança depende de uma regra que o sistema já segue e ninguém escreveu, registre a regra marcada "(observada no sistema)", para eu confirmar quando ler.

## Como escrever
- Uma regra por linha, curta, com um código na frente (ex.: `PAG-03`), em linguagem de negócio que eu entenda lendo. Sem nome de arquivo, função ou tabela.
- Sempre que der, cada regra tem um teste automatizado que a confere, e o teste cita o código da regra. Assim, sair da especificação faz um teste falhar, em vez de depender da sua memória.
- Regra mudou: troque o texto. Não guarde a versão antiga no arquivo; o histórico fica nas versões do projeto.

## Antes de cada mudança
- Antes de mexer num assunto, leia a especificação dele.
- Se o que eu pedi contradiz uma regra registrada, não decida sozinho e não mude calado. Pare e mostre o conflito: qual regra, o que ela diz hoje e o que o pedido faria. Pergunte: "Mudo a regra ou mantenho como está?"
- Vale também para efeito colateral: se a mudança quebra a regra de outro assunto (por exemplo, o teste de outra regra falha), avise antes de seguir.
- Se eu decidir mudar, atualize a especificação junto com o código e o teste, na mesma versão.
