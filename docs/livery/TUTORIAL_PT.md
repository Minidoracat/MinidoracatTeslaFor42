# Tutorial: faça um Cybertruck policial preto e branco

[English](TUTORIAL.md)

Este passo a passo vai de um gabarito em branco até o carro rodando no jogo. As regras completas de cada campo estão no [guia do autor](README.md); aqui fazemos o caminho inteiro uma vez.

![Resultado: um Cybertruck policial preto e branco no jogo, ao lado de um Cybertruck de fábrica](tutorial/result.jpg)

## Do que você precisa

- Project Zomboid Build 42 com [Tesla Collection](https://steamcommunity.com/sharedfiles/filedetails/?id=3829501237) inscrito (`42.22.2-0.16.0` ou posterior).
- Um editor de imagens com camadas que salve PNG transparente (Krita, GIMP, Photopea ou Photoshop funcionam).
- Para testar a ferramenta sem desenhar, baixe as cinco vistas de exemplo
  ([esquerda](tutorial/sample/left.png), [direita](tutorial/sample/right.png), [topo](tutorial/sample/top.png), [frente](tutorial/sample/front.png), [traseira](tutorial/sample/rear.png)) e pule para o passo 3.

## Passo 1: escolha o carro e baixe os gabaritos

Abra a ferramenta: <https://minidoracat.github.io/MinidoracatTeslaFor42/livery/>

Ela roda no seu navegador e não envia nada para fora. O idioma e o tema claro / escuro ficam no canto superior direito.

![Passo 1 na tela](tutorial/pt/step1.png)

1. **Modelo**: escolha `Tesla Cybertruck (Cyberbeast)`.
2. **Cor base (áreas sem pintura)**: escolha `Preto furtivo`. Tudo o que você não pintar recebe essa cor, então uma viatura preta e branca só precisa ter as partes brancas pintadas.
3. **Acabamento da pintura**: escolha `Brilhante` (o Cybertruck começa em `Aço inox`).
4. Clique em **Baixar 5 gabaritos de linhas (.zip)** e extraia o arquivo. Você recebe `cybertruck_template_left.png` e os gabaritos da direita, topo, frente e traseira.

## Passo 2: pinte sobre os gabaritos

O gabarito tem esta aparência. A carroceria (parte clara) é onde a pintura pega; vidros, faróis, rodas e o acabamento cinza-escuro continuam de fábrica, não importa o que você pinte por cima.

![O gabarito da vista esquerda](tutorial/template-left.png)

Abra o gabarito no seu editor, **crie uma nova camada** e pinte nela:

![Uma camada sobre o gabarito: painel branco na porta, POLICE, distintivo, LOUISVILLE](tutorial/paint-layers.png)

Quando terminar, **oculte a camada do gabarito** e salve como PNG. A imagem salva guarda só o que você pintou; o resto fica transparente (o quadriculado cinza abaixo indica transparência):

![Imagem exportada: apenas as partes pintadas, o resto transparente](tutorial/paint-export.png)

Faça o mesmo para as cinco vistas. Fique atento:

- Mantenha cada imagem no tamanho exato do gabarito. Não corte nem redimensione.
- A vista direita mostra o carro pelo lado direito dele: escreva o texto no sentido normal, sem espelhar.
- Você pode deixar uma vista de fora; esse lado fica na cor base.
- Deixe os textos grandes: pelo menos 64 px de altura no gabarito, senão borram no jogo.
- Mantenha `left`, `right`, `top`, `front` ou `rear` no nome de cada arquivo: a ferramenta usa isso para encaixar a imagem no lugar certo.
- Mais detalhes no guia do autor em “[Drawing tips](README.md#drawing-tips)”.

## Passo 3: solte as imagens e confira a prévia

![Passo 3 na tela](tutorial/pt/step3.png)

1. Arraste os cinco PNGs de uma vez para **Solte até 5 PNGs aqui juntos** (ou clique em **Escolher arquivos** e selecione-os).
2. Cada imagem entra no seu espaço pelo nome do arquivo. Um espaço também aceita uma imagem individual: arraste-a até lá ou clique em **Procurar**.
3. Marque **Incluir giroflex** para colocar a barra de luzes com sirene no teto; o menu **Cor das lentes** logo abaixo mantém **Vermelho / azul (polícia)** ou troca para **Vermelho / vermelho (bombeiros)** ou **Azul / azul (ambulância)**. A linha seguinte, **Incluir para-choque de empurrar policial**, adiciona o para-choque dianteiro (Cybertruck, Model 3, Model Y, Model X); neste exemplo deixamos desmarcado. O Model 3 também tem **Incluir luminoso de táxi no teto**.
4. A prévia à direita atualiza sozinha. **Prévia 3D** mostra o carro: arraste para girar, use o scroll para dar zoom. Os efeitos brilhante e fosco apenas se aproximam do visual do jogo.
5. **Textura plana** mostra a textura inteira aberta, como o jogo a utiliza. Se algo ficou fora do lugar, corrija no editor e solte a imagem de novo.

## Passo 4: dê nome e baixe

![Passo 4 na tela](tutorial/pt/step4.png)

1. **Nome no jogo**: por exemplo `Louisville Police` (aparece no app do celular e no painel).
2. **Sufixo do ID da pintura**: por exemplo `Patrol`.
3. **Mod ID**: por exemplo `MyPoliceTesla`. Apenas letras ASCII, dígitos e sublinhado.
4. **Nome do MOD (opcional)**: por exemplo `My Police Tesla`. Os jogadores veem esse nome na lista de mods do jogo; se ficar vazio, usa o Mod ID.
5. A caixa abaixo mostra o ID deste carro no jogo: `Base.MyPoliceTesla_Cybertruck_Patrol`.
6. Clique em **Baixar pacote do MOD (.zip)**.
7. Uma caixa verde indica onde extrair e repete o ID do veículo para gerar no jogo.
8. Para colocar mais pinturas no mesmo pacote (do mesmo carro ou de outro), clique em **+ Adicionar outra pintura ao pacote** antes de baixar: esta pintura vai para a lista, os dois nomes são limpos e você faz a próxima a partir do passo 1. Depois, **Baixar pacote do MOD (.zip)** junta a lista e a pintura na tela em um único zip.

O Mod ID e os IDs dos veículos não podem mudar depois que você publicar: alterá-los transforma os carros nos saves dos jogadores em outros veículos. Escolha-os antes de preencher.

## Passo 5: instale no jogo

Extraia o zip para `%USERPROFILE%\Zomboid\mods\`. Deve ficar assim:

```
Zomboid\mods\MyPoliceTesla\
├─ README.txt
├─ common\ …
└─ 42\
   ├─ mod.info
   └─ media\ …
```

Abra o jogo e ative tanto **Tesla Collection** quanto o seu **My Police Tesla** na lista de mods.

## Passo 6: veja o carro no jogo

Um pacote de pinturas não coloca carros no mundo sozinho. Primeiro gere um pelo menu debug ou gerador de veículos de admin; o ID do veículo é `Base.MyPoliceTesla_Cybertruck_Patrol`.

![O resultado visto de quatro direções](tutorial/result.jpg)

Ele é um Cybertruck em tudo: bateria, carregamento, painel, app do celular e melhorias funcionam exatamente como no modelo de fábrica, só muda o visual. Aperte V para abrir o menu radial e ligar o giroflex e a sirene.

## Depois: adicione pinturas ao mesmo pacote

Guarde o zip. Para adicionar mais carros outro dia:

![Adicionando a um pacote criado antes](tutorial/pt/step7.png)

1. Abra a ferramenta e, antes de adicionar qualquer coisa, solte o zip antigo em **Já tem um pacote de pinturas? Solte o .zip aqui para adicionar mais** (ou clique em **Escolher .zip**).
2. O Mod ID fica travado no do pacote, para os carros que já existem nos saves dos jogadores manterem seus IDs. **Esvaziar pacote** destrava esse campo.
3. As pinturas antigas vêm primeiro na lista, marcadas como “Carregado de” e o nome do zip. Elas não podem ser removidas uma a uma: nos saves, esses carros virariam outros carros.
4. Faça a nova pintura (passos 1 a 4) e clique em **Baixar pacote do MOD (.zip)**. Extraia por cima da pasta antiga em `Zomboid\mods\`. Se você editou `mod.info` ou `README.txt` à mão, a ferramenta mantém a sua versão e lista as linhas que teria adicionado; os outros arquivos que você colocou no pacote voltam sem alteração.

## Próximos passos

- Fazer o carro aparecer no mundo por conta própria (no estacionamento de uma delegacia, por exemplo): guia do autor, “[4. Putting the cars in the world](README.md#4-putting-the-cars-in-the-world)”.
- Leia antes de publicar na Oficina: “[5. Rules that keep saves safe](README.md#5-rules-that-keep-saves-safe)” e “[6. Licence](README.md#6-licence)”.
- A pintura não aparece ou o carro não funciona como um Tesla: procure `livery <id> refused` no `console.txt`; os motivos estão listados na seção 2 do guia do autor.
