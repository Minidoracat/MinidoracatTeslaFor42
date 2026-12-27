# Tutorial: faça um Cybertruck policial preto e branco

[English](TUTORIAL.md)

Este passo a passo vai de um gabarito em branco até o carro rodando no jogo. As regras completas de cada campo estão no [guia do autor](README.md); aqui fazemos o caminho inteiro uma vez.

![Resultado: um Cybertruck policial preto e branco no jogo, ao lado de um Cybertruck de fábrica](tutorial/result.jpg)

Há dois jeitos de fazer uma pintura:

- **Só uma cor nova**: escolha uma cor, dê nome à pintura e baixe. Sem editor de imagens nem gabaritos. O Cybertruck rosa logo abaixo leva um minuto.
- **Com gráficos**: pinte sobre os gabaritos do carro num editor de imagens e solte as imagens na ferramenta. Os passos 1 a 6 fazem a viatura assim.

Os acessórios (giroflex, para-choque de empurrar, luminoso de táxi) também não precisam de editor de imagens: dá para adicioná-los a uma cor lisa.

## Do que você precisa

- Project Zomboid Build 42 com [Tesla Collection](https://steamcommunity.com/sharedfiles/filedetails/?id=3829501237) inscrito (`42.22.2-0.16.0` ou posterior).
- Só para gráficos: um editor de imagens com camadas que salve PNG transparente (Krita, GIMP, Photopea ou Photoshop funcionam).
- Para testar os gráficos sem desenhar, baixe as cinco vistas de exemplo
  ([esquerda](tutorial/sample/left.png), [direita](tutorial/sample/right.png), [topo](tutorial/sample/top.png), [frente](tutorial/sample/front.png), [traseira](tutorial/sample/rear.png)) e pule para o passo 3.

## Início rápido: um Cybertruck rosa, sem desenhar

Abra a ferramenta: <https://minidoracat.github.io/MinidoracatTeslaFor42/livery/>

Ela roda no seu navegador e não envia nada para fora. O idioma, o tema claro / escuro e este tutorial ficam no canto superior direito (no menu numa tela estreita).

![Um Cybertruck rosa chamado Pink, pronto para baixar](tutorial/pt/solid.png)

1. Em **Carro e pintura**, **Modelo**: escolha `Tesla Cybertruck (Cyberbeast)`.
2. Clique na cor **Personalizada** e digite `#EE91AF`. A prévia fica rosa. Mantenha o **Acabamento da pintura** com que o carro começa.
3. **Gráficos e acessórios (opcional)** mostra “Pintura sólida · sem imagens”: deixe fechado.
4. Em **Nome e download**, **Nome no jogo**: digite `Pink`.
5. A ferramenta preenche os IDs para você: um Mod ID como `Paint_7K3M9Q` (`Paint_` e seis letras ou dígitos aleatórios) e o sufixo do ID da pintura `L01`. O ID do veículo abaixo da prévia fica como `Base.Paint_7K3M9Q_Cybertruck_L01`. Você pode mudá-los em **Personalizar IDs e nome do MOD** antes de adicionar a pintura à lista ou baixá-la (o passo 4 mostra como).
6. Clique em **Baixar pacote do MOD (.zip)** e depois instale e gere o carro como nos passos 5 e 6.

## Passo 1: escolha o carro e a pintura e baixe os gabaritos

![Passo 1 na tela](tutorial/pt/step1.png)

1. **Modelo**: escolha `Tesla Cybertruck (Cyberbeast)`.
2. **Cor base (áreas sem pintura)**: clique em `Preto furtivo`. Tudo o que você não pintar recebe essa cor, então uma viatura preta e branca só precisa ter as partes brancas pintadas. Cada cor mostra o nome e o código hexadecimal; você também pode escolhê-las pelo teclado.
3. **Acabamento da pintura**: escolha `Brilhante` (o Cybertruck começa em `Aço inox`).
4. Em **Gráficos e acessórios (opcional)**, abra **Adicionar gráficos · gabaritos e PNG**.
5. Clique em **Baixar 5 gabaritos de linhas (.zip)** e extraia o arquivo. Você recebe `cybertruck_template_left.png` e os gabaritos da direita, topo, frente e traseira. Esse zip serve só para desenhar: não é um MOD e não se instala.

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

## Passo 3: solte as imagens, adicione acessórios e confira a prévia

![Passo 3 na tela](tutorial/pt/step3.png)

1. Em **Adicionar gráficos · gabaritos e PNG**, arraste os cinco PNGs de uma vez para **Solte até 5 PNGs aqui juntos** (ou clique em **Escolher arquivos** e selecione-os).
2. Cada imagem entra no seu espaço pelo nome do arquivo. Um espaço também aceita uma imagem individual: arraste-a até lá ou clique em **Procurar**. Se uma imagem não tiver o tamanho do gabarito, o espaço avisa e esse lado fica na cor base até você trocá-la.
3. Abra **Adicionar acessórios** e escolha **Incluir giroflex** para colocar a barra de luzes com sirene no teto; o menu **Cor das lentes** mantém **Vermelho / azul (polícia)** ou troca para **Vermelho / vermelho (bombeiros)** ou **Azul / azul (ambulância)**. O giroflex e o luminoso de táxi dividem o teto, então você escolhe um deles ou **Sem acessório no teto** (o Model 3 também oferece **Incluir luminoso de táxi no teto**). **Incluir para-choque de empurrar policial** adiciona o para-choque dianteiro (Cybertruck, Model 3, Model Y, Model X); neste exemplo deixamos desmarcado.
4. A prévia à direita atualiza sozinha. **Prévia 3D** mostra o carro: arraste para girar, use o scroll para dar zoom ou os botões de **Rotação e zoom**. Os efeitos brilhante e fosco apenas se aproximam do visual do jogo.
5. **Textura plana** mostra a textura inteira aberta, como o jogo a utiliza. Se algo ficou fora do lugar, corrija no editor e solte a imagem de novo.

Trocar de carro apaga as imagens (cada carro tem seus próprios gabaritos); a ferramenta pergunta antes.

## Passo 4: dê nome e baixe

![Passo 4 na tela](tutorial/pt/step4.png)

1. **Nome no jogo**: `Louisville Police` (aparece no app do celular e no painel).
2. Abra **Personalizar IDs e nome do MOD**. A ferramenta já preencheu um Mod ID e um sufixo; este exemplo os substitui:
   - **Sufixo do ID da pintura**: `Patrol`.
   - **Mod ID**: `MyPoliceTesla`. Apenas letras ASCII, dígitos e sublinhado.
   - **Nome do MOD (opcional)**: `My Police Tesla`. Os jogadores veem esse nome na lista de mods do jogo; se ficar vazio, usa o Mod ID.
3. O ID do veículo abaixo da prévia é o ID deste carro no jogo: `Base.MyPoliceTesla_Cybertruck_Patrol`.
4. Clique em **Baixar pacote do MOD (.zip)**. A linha abaixo do botão lembra que o carro não aparece sozinho no mundo: você o gera depois de instalar.

O Mod ID e os IDs dos veículos não podem mudar depois que você publicar: alterá-los transforma os carros nos saves dos jogadores em outros veículos. Mude-os antes de adicionar a pintura à lista ou baixá-la pela primeira vez; depois disso, o pacote os mantém.

Depois do download, uma caixa mostra o que fazer:

![A caixa depois do download: extrair, ativar os dois mods, gerar o carro](tutorial/pt/done.png)

- Onde extrair e qual arquivo conferir (passo 5), e os dois mods a ativar.
- **Gere seu veículo**: como gerá-lo (passo 6), com o ID do veículo e um botão **Copiar**.
- Guarde o zip: você vai precisar dele para adicionar mais pinturas a este pacote depois.
- **Ajustar esta pintura e baixar de novo**: mude algo e baixe outra vez. O zip continua com uma pintura só.
- **Adicionar à lista e fazer outra**: veja a seção seguinte.

### Mais pinturas no mesmo pacote

O download sempre inclui a pintura na tela, mas ela só entra na lista do pacote quando você clica em **Adicionar à lista e fazer outra**. Para adicionar um táxi depois da viatura:

1. Clique em **Adicionar à lista e fazer outra**. A viatura vai para a lista e os nomes são limpos; as imagens e os acessórios ficam (“Usando os gráficos e acessórios anteriores.”). **Limpar gráficos e acessórios** os remove.
2. **Modelo**: escolha `Tesla Model 3 Performance` e confirme que as imagens serão apagadas. Escolha uma cor.
3. **Adicionar acessórios**: escolha **Incluir luminoso de táxi no teto**.
4. **Nome no jogo**: `City Taxi`. Em **Personalizar IDs e nome do MOD**, **Sufixo do ID da pintura**: `Taxi`. O Mod ID continua `MyPoliceTesla`, então o ID do veículo é `Base.MyPoliceTesla_Model3_Taxi`.
5. Clique em **Baixar 2 pinturas (.zip)**: um único zip traz os dois carros.

Uma pintura nova sem nome não é baixada: se você mudou a cor, as imagens ou os acessórios sem dar nome, a ferramenta pergunta se você quer **Continuar nomeando** ou **Baixar só a lista**. Quando a ferramenta escolhe o sufixo (`L01`, `L02` etc.), ela pula qualquer ID de veículo que já esteja na lista, sem diferenciar maiúsculas de minúsculas.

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

Um pacote de pinturas não coloca carros no mundo sozinho. Primeiro gere um com o ID de veículo `Base.MyPoliceTesla_Cybertruck_Patrol`:

- Single player: abra o jogo no modo debug e use o gerador de veículos.
- Multiplayer: peça a um admin para ativar os dois mods no servidor e gerar o carro com esse ID.

![O resultado visto de quatro direções](tutorial/result.jpg)

Ele é um Cybertruck em tudo: bateria, carregamento, painel, app do celular e melhorias funcionam exatamente como no modelo de fábrica, só muda o visual. Aperte V para abrir o menu radial e ligar o giroflex e a sirene.

## Depois: adicione pinturas ao mesmo pacote

Guarde o zip. A ferramenta não guarda suas pinturas antigas; para adicionar mais carros ao pacote outro dia, você precisa desse zip:

![Adicionando a um pacote criado antes](tutorial/pt/step7.png)

1. Abra a ferramenta. Ela mostra o nome do último zip baixado; é só um lembrete. Clique em **Abrir .zip existente** e escolha o zip original, ou solte-o em **Solte aqui o .zip original para adicionar mais pinturas.** Se você já tiver um rascunho ou uma lista, a ferramenta pede para baixá-los antes ou descartá-los.
2. O Mod ID fica travado no do pacote, para os carros que já existem nos saves dos jogadores manterem seus IDs. Para usar outro ID, clique em **Começar um pacote novo**.
3. As pinturas antigas vêm primeiro na lista, marcadas como “Carregado de” e o nome do zip, com os IDs somente leitura. Elas não podem ser renomeadas nem removidas uma a uma: nos saves, esses carros virariam outros carros.
4. Faça a nova pintura (passos 1 a 4) e clique em **Baixar 2 pinturas (.zip)** (o número conta as pinturas antigas e as novas). Faça uma cópia de segurança da pasta antiga e extraia o zip por cima dela em `Zomboid\mods\`. Se você editou `mod.info` ou `README.txt` à mão, a ferramenta mantém a sua versão e lista as linhas que teria adicionado; os outros arquivos que você colocou no pacote voltam sem alteração.

Não comece um pacote novo com o mesmo Mod ID no lugar disso: um zip sem as pinturas antigas substituiria a pasta antiga, e esses carros sumiriam dos saves.

## Pintar um semirreboque

Os mesmos passos valem para os semirreboques do Semi: em **Modelo**, escolha `Tesla Semi 53ft Dry Van Trailer`, `Tesla Semi 28ft Dry Van Trailer` ou `Tesla Semi 40ft Container Trailer`. O que muda em relação a um carro:

- O semirreboque de 28 pés e o contêiner de 40 pés precisam do Tesla Collection `42.23.0-0.28.0` ou posterior. As versões anteriores não têm essas duas carrocerias e as pinturas delas não funcionam lá: avise onde você publicar o pacote.
- Um semirreboque tem um único acabamento, **Pintura de reboque**, e não aceita acessórios.
- **Semirreboque de 28 pés**: dá para pintar os painéis lisos grandes das laterais, da frente, do teto e das portas traseiras. As bordas metálicas, as longarinas e tudo abaixo do piso continuam de fábrica, como no de 53 pés.
- **Contêiner de 40 pés**: dá para pintar a caixa inteira, inclusive as quatro colunas dos cantos; só o chassi embaixo continua de fábrica. As muitas linhas verticais dos gabaritos lateral e frontal são as ondulações das paredes: pinte por cima delas sem problema.
- Para o seu semirreboque aparecer no mundo por conta própria, adicione-o à tabela dele: guia do autor, “[Semi and trailer](README.md#semi-and-trailer)”.

## Próximos passos

- Fazer o carro aparecer no mundo por conta própria (no estacionamento de uma delegacia, por exemplo): guia do autor, “[4. Putting the cars in the world](README.md#4-putting-the-cars-in-the-world)”.
- Leia antes de publicar na Oficina: “[5. Rules that keep saves safe](README.md#5-rules-that-keep-saves-safe)” e “[6. Licence](README.md#6-licence)”.
- A pintura não aparece ou o carro não funciona como um Tesla: procure `livery <id> refused` no `console.txt`; os motivos estão listados na seção 2 do guia do autor.
