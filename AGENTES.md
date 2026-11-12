# Diretivas para os agentes

## Documentação
- Se houver dúvida ou ambiguidade sobre como implementar um sistema, ou suspeita de que a Godot
  já tenha um sistema pronto para isso, pesquise direto na documentação oficial antes de
  implementar.

## Sem overengineering
- Não recrie sistemas complexos nem crie abstrações prevendo o futuro, a menos que tenham sido
  pedidos ou já estejam mapeados como necessários.
- Dentro de cada sistema, priorize funcionar, ter nomes claros e ser fácil de entender, acima de
  arquitetura limpa.
- Entre sistemas, priorize o desacoplamento, para que refatorar, testar e corrigir um não quebre
  os outros nem dificulte a depuração.

## Erros visíveis
- Não escreva guardas que engolem erros em silêncio. Quando algo der errado, o erro tem que
  aparecer (`push_error`, `assert` ou falha clara) para ser corrigido.

## UX e feedback visual
- Ao implementar um sistema ou uma representação visual, priorize UX, coesão e feedback visual
  para o usuário.
- Nunca crie menus ou telas com layout provisório. Os assets podem ser provisórios; a disposição
  do layout, não.
