# Kılavuz: siyah-beyaz bir polis Cybertruck'ı yapın

[English](TUTORIAL.md)

Bu adım adım anlatım, boş bir şablondan başlayıp arabayı oyunda görmenize kadar ilerler. Her alanın tüm kuralları [yazar kılavuzunda](README.md) yer alır; bu sayfa yalnızca akışı baştan sona bir kez gösterir.

![Sonuç: oyunda siyah-beyaz bir polis Cybertruck'ı, yanında fabrika çıkışı Cybertruck](tutorial/result.jpg)

Kaplama yapmanın iki yolu vardır:

- **Yalnızca yeni bir renk**: bir renk seçin, kaplamaya ad verin ve indirin. Görsel düzenleyici de şablon da gerekmez. Hemen aşağıdaki pembe Cybertruck bir dakika sürer.
- **Grafiklerle**: aracın şablonlarına bir görsel düzenleyicide çizin ve görselleri araca bırakın. 1'den 6'ya kadar olan adımlar polis arabasını bu yolla yapar.

Aksesuarlar (tepe lâmbası, itme tamponu, taksi tabelası) için de görsel düzenleyici gerekmez: düz renkli bir araca da eklenebilir.

## Gerekenler

- [Tesla Collection](https://steamcommunity.com/sharedfiles/filedetails/?id=3829501237) abone olunmuş Project Zomboid Build 42 (`42.22.2-0.16.0` veya üzeri).
- Yalnızca grafikler için: katmanlı çalışan ve saydam PNG kaydedebilen bir görsel düzenleyici (Krita, GIMP, Photopea, Photoshop hepsi uygundur).
- Çizim yapmadan grafikleri denemek için beş örnek görünümü indirin
  ([sol](tutorial/sample/left.png), [sağ](tutorial/sample/right.png), [üst](tutorial/sample/top.png), [ön](tutorial/sample/front.png), [arka](tutorial/sample/rear.png)) ve doğrudan 3. adıma geçin.

## Hızlı başlangıç: çizim yapmadan pembe bir Cybertruck

Aracı açın: <https://minidoracat.github.io/MinidoracatTeslaFor42/livery/>

Tarayıcınızda çalışır ve hiçbir şey yüklemez. Dil, açık / koyu tema ve bu kılavuz sağ üsttedir (dar ekranda **Menü** içinde).

![Pink adlı pembe bir Cybertruck, indirmeye hazır](tutorial/tr/solid.png)

1. **Araç ve Boya** altında, **Model**: `Tesla Cybertruck (Cyberbeast)` seçin.
2. **Özel** renge tıklayıp `#EE91AF` yazın. Önizleme pembeye döner. **Boya Yüzeyi** aracın varsayılanında kalsın.
3. **Grafikler ve Aksesuarlar (isteğe bağlı)** "Düz boya · görsel gerekmez" der: kapalı bırakın.
4. **Adlandırma ve İndirme** altında, **Oyun İçi Görünen Ad**: `Pink` yazın.
5. Araç ID'leri sizin için doldurur: `Paint_7K3M9Q` gibi bir Mod ID (`Paint_` ve rastgele altı harf ya da rakam) ve `L01` kaplama ID soneki. Önizlemenin altındaki araç ID'si `Base.Paint_7K3M9Q_Cybertruck_L01` gibi görünür. Kaplamayı listeye ilk kez eklemeden veya indirmeden önce bunları **ID'leri ve Mod Adını Özelleştir** altında değiştirebilirsiniz (4. adım gösterir).
6. **Mod Paketini İndir (.zip)** düğmesine tıklayın, ardından aracı 5. ve 6. adımlardaki gibi kurup spawn edin.

## Adım 1: aracı ve rengi seçin, ardından şablonları indirin

![Ekranda Adım 1](tutorial/tr/step1.png)

1. **Model**: `Tesla Cybertruck (Cyberbeast)` seçin.
2. `Stealth Siyah` rengine tıklayın. Boyamadığınız her yer bu rengi alır; bu yüzden siyah-beyaz bir polis arabası için yalnızca beyaz kısımları boyamanız yeterlidir. Her renk adını ve onaltılık kodunu gösterir; klavyeyle de seçilebilir.
3. **Boya Yüzeyi**: `Parlak` seçin (Cybertruck varsayılan olarak `Paslanmaz Çelik` ile başlar).
4. **Grafikler ve Aksesuarlar (isteğe bağlı)** içinde **Grafik Ekle · şablonlar ve PNG** bölümünü açın.
5. **5 Çizim Şablonunu İndir (.zip)** düğmesine tıklayıp arşivi çıkarın. `cybertruck_template_left.png` ile sağ, üst, ön ve arka şablonları elde edersiniz. Bu zip yalnızca çizim içindir: mod değildir ve kurulmaz.

## Adım 2: şablonların üzerine çizin

Bir şablon böyle görünür. Boya gövdeye (açık renk kısım) uygulanır; camlar, farlar, tekerlekler ve koyu gri kaplamalar üzerine ne boyarsanız boyayın fabrika çıkışı kalır.

![Sol görünüm şablonu](tutorial/template-left.png)

Şablonu düzenleyicinizde açın, **yeni bir katman ekleyin** ve bu katmanın üzerine boyayın:

![Şablon üzerinde bir katman: beyaz kapı paneli, POLICE, rozet, LOUISVILLE](tutorial/paint-layers.png)

İşiniz bitince **şablon katmanını gizleyin** ve PNG olarak kaydedin. Kaydedilen görselde yalnızca çizdikleriniz yer alır; geri kalanı saydamdır (aşağıdaki gri dama deseni saydamlığı gösterir):

![Dışa aktarılan görsel: yalnızca boyanan kısımlar, geri kalanı saydam](tutorial/paint-export.png)

Beş görünümün tamamı için aynı işlemi yapın. Unutmayın:

- Her görseli şablonla aynı boyutta tutun. Kırpmayın veya ölçeklemeyin.
- Sağ görünüm, aracın sağ tarafından görünüşüdür: yazıları ters çevirmeden normal yönde yazın.
- Bir görünümü boş bırakabilirsiniz; o taraf taban renginde kalır.
- Yazıları büyük tutun: şablon üzerinde en az 64 px yüksekliğinde olsun, yoksa oyunda bulanıklaşır.
- Her dosya adında `left`, `right`, `top`, `front` veya `rear` sözcüğünü koruyun: araç, görseli doğru yerine koymak için buna bakar.
- Ayrıntılar yazar kılavuzundaki "[Drawing tips](README.md#drawing-tips)" bölümündedir.

## Adım 3: görselleri bırakın, aksesuar ekleyin ve önizlemeyi kontrol edin

![Ekranda Adım 3](tutorial/tr/step3.png)

1. **Grafik Ekle · şablonlar ve PNG** altında beş PNG'yi birden **5 PNG dosyasını buraya birlikte bırakın** alanına sürükleyin (veya **Dosyaları Seç** düğmesine basıp seçin).
2. Her görsel dosya adına göre kendi yuvasına yerleşir. Bir yuva tek görsel de kabul eder: oraya sürükleyin veya o yuvanın **Göz At** düğmesine tıklayın. Bir görsel şablonun boyutunda değilse yuvası bunu söyler ve siz değiştirene kadar taban renginde kalır.
3. **Aksesuar Ekle** bölümünü açın ve tavanda tepe lâmbası ve siren için **Tepe lâmbası ekle** seçeneğini seçin; **Lens renkleri** menüsünde **Kırmızı / mavi (polis)** kalabilir ya da **Kırmızı / kırmızı (itfaiye)** veya **Mavi / mavi (ambulans)** seçilebilir. Tepe lâmbası ve taksi tabelası tavanda aynı yeri kullanır; bu yüzden ikisinden birini ya da **Tavan aksesuarı yok** seçeneğini seçersiniz (**Taksi tepe tabelası ekle** yalnızca Model 3'te vardır). **Polis itme tamponu ekle** ön tampona bir itme tamponu ekler (Cybertruck, Model 3, Model Y, Model X); bu örnekte işaretsiz bırakıyoruz.
4. Sağdaki önizleme kendiliğinden güncellenir. **3B Araç Önizleme** aracı gösterir: döndürmek için sürükleyin, yakınlaştırmak için fare tekerleğini kullanın ya da **Döndürme ve Yakınlaştırma** altındaki düğmeleri kullanın. Parlak ve mat yüzeyler oyun içi görünüme yalnızca yaklaşık olarak benzer.
5. **Düz Doku**, oyunun kullandığı tüm kaplamayı düz açılmış hâlde gösterir. Bir parça yanlış yere oturmuşsa düzenleyicinizde düzeltip görseli yeniden bırakın.

Aracı değiştirmek görselleri siler (her aracın kendi şablonları vardır); araç bunu yapmadan önce sorar.

## Adım 4: adlandırın ve indirin

![Ekranda Adım 4](tutorial/tr/step4.png)

1. **Oyun İçi Görünen Ad**: `Louisville Police` (telefon uygulamasında ve göstergede görünür).
2. **ID'leri ve Mod Adını Özelleştir** bölümünü açın. Araç bir Mod ID ve sonek doldurmuştur; bu örnek onları değiştirir:
   - **Kaplama ID Soneki**: `Patrol`.
   - **Mod ID**: `MyPoliceTesla`. Yalnızca ASCII harfler, rakamlar ve alt çizgi kullanın. Başka bir modla aynı adı vermeyin.
   - **Mod Adı (isteğe bağlı)**: `My Police Tesla`. Oyuncular bunu oyunun mod listesinde görür; boş bırakılırsa Mod ID kullanılır.
3. Önizlemenin altındaki araç ID'si, bu aracın oyundaki ID'sidir: `Base.MyPoliceTesla_Cybertruck_Patrol`.
4. **Mod Paketini İndir (.zip)** düğmesine tıklayın. Düğmenin altındaki satır, aracın dünyada kendiliğinden belirmediğini hatırlatır: kurulumdan sonra onu spawn edersiniz.

Mod ID ve araç ID'leri yayınlandıktan sonra değiştirilemez: değiştirmek oyuncuların kayıtlı oyunlarındaki araçları başka araçlara dönüştürür. Kaplamayı listeye ilk kez eklemeden veya indirmeden önce değiştirin; sonrasında paket onları korur.

İndirmeden sonra bir kutu sırada ne yapacağınızı söyler:

![İndirmeden sonraki kutu: çıkarın, iki modu etkinleştirin, aracı spawn edin](tutorial/tr/done.png)

- Nereye çıkaracağınız ve hangi dosyayı kontrol edeceğiniz (5. adım) ile etkinleştirilecek iki mod.
- **Aracınızı Spawn Edin**: nasıl spawn edileceği (6. adım), araç ID'si ve bir **Kopyala** düğmesi.
- Zip'i saklayın: bu pakete daha sonra kaplama eklemek için ona ihtiyacınız olacak.
- **Bu kaplamayı düzenleyip tekrar indir**: bir şeyi değiştirip yeniden indirin. Zip yine tek bir kaplama içerir.
- **Listeye Ekle ve Yenisini Yap**: bir sonraki bölüme bakın.

### Aynı pakette birden çok kaplama

İndirme her zaman ekrandaki kaplamayı içerir, ancak kaplama paketin listesine yalnızca **Listeye Ekle ve Yenisini Yap** düğmesine tıkladığınızda girer. Polis arabasından sonra bir taksi eklemek için:

1. **Listeye Ekle ve Yenisini Yap** düğmesine tıklayın. Polis arabası listeye girer ve adlar temizlenir; görseller ve aksesuarlar kalır ("Önceki grafikler ve aksesuarlar kullanılıyor."). **Grafikleri ve Aksesuarları Temizle** onları boşaltır.
2. **Model**: `Tesla Model 3 Performance` seçin ve görsellerin silinmesini onaylayın. Bir renk seçin.
3. **Aksesuar Ekle**: **Taksi tepe tabelası ekle** seçeneğini seçin.
4. **Oyun İçi Görünen Ad**: `City Taxi`. **ID'leri ve Mod Adını Özelleştir** altında **Kaplama ID Soneki**: `Taxi`. Mod ID `MyPoliceTesla` olarak kalır, bu yüzden araç ID'si `Base.MyPoliceTesla_Model3_Taxi` olur.
5. **2 kaplamayı indir (.zip)** düğmesine tıklayın: tek bir zip iki aracı da içerir.

Adsız bıraktığınız yeni bir kaplama indirilmez: rengi, görselleri veya aksesuarları ad vermeden değiştirdiyseniz araç **Adlandırmaya Devam Et** mi yoksa **Yalnızca Listeyi İndir** mi diye sorar. Soneki araç kendisi seçtiğinde (`L01`, `L02` vb.) listedeki her araç ID'sini, büyük/küçük harf farkı gözetmeden atlar.

## Adım 5: kurulum

Zip dosyasını `%USERPROFILE%\Zomboid\mods\` klasörüne çıkarın. Şöyle görünmelidir (`MyPoliceTesla\42\mod.info` dosyasının olduğunu kontrol edin):

```
Zomboid\mods\MyPoliceTesla\
├─ README.txt
├─ common\ …
└─ 42\
   ├─ mod.info
   └─ media\ …
```

Oyunu başlatın ve mod listesinde hem **Tesla Collection** hem de **My Police Tesla** modunuzu etkinleştirin.

## Adım 6: aracı oyunda görün

Kaplama paketi araçları kendiliğinden dünyaya yerleştirmez. Önce `Base.MyPoliceTesla_Cybertruck_Patrol` araç ID'siyle bir tane spawn edin:

- Tek oyunculu: oyunu hata ayıklama (debug) modunda başlatın ve araç spawn menüsünü kullanın.
- Çok oyunculu: bir yöneticiden iki modu da sunucuda etkinleştirmesini ve aracı bu ID ile spawn etmesini isteyin.

![Dört yönden sonuç](tutorial/result.jpg)

Her yönüyle bir Cybertruck'tır: batarya, şarj, gösterge, telefon uygulaması ve yükseltmeler fabrika aracındaki gibi çalışır, yalnızca görünüm değişir. Tepe lâmbasını ve sireni açıp kapatmak için V tuşuyla radyal menüyü açın.

## Daha sonra: aynı pakete kaplama ekleyin

Zip dosyasını saklayın. Araç eski kaplamalarınızı saklamaz; bu yüzden başka bir gün pakete yeni araçlar eklemek için o zip gerekir:

![Daha önce yaptığınız pakete ekleme](tutorial/tr/step7.png)

1. Aracı açın. Son indirdiğiniz zip'in adını gösterir; bu yalnızca bir hatırlatmadır. **Mevcut .zip'i Aç** düğmesine tıklayıp orijinal zip'inizi seçin ya da onu "Daha fazla kaplama eklemek için orijinal .zip dosyanızı buraya bırakın." alanına bırakın. Elinizde bir taslak veya liste varsa araç önce onu indirmenizi ya da silmenizi ister.
2. Oyuncuların kayıtlarındaki araçların ID'lerini koruması için Mod ID eski paketin ID'sine kilitlenir ("Bu paketin Mod ID'si kilitli"). Başka bir ID kullanmak için **Yeni Paket Başlat** düğmesine tıklayın.
3. Eski kaplamalar listede en üstte yer alır, zip'in adıyla "dosyasından yüklendi" şeklinde işaretlenir ve ID'leri salt okunurdur. Yeniden adlandırılamaz veya tek tek kaldırılamazlar: kayıtlardaki araçları başka araçlara dönüşür.
4. Yeni kaplamayı yapın (1'den 4'e kadar adımlar) ve **2 kaplamayı indir (.zip)** düğmesine tıklayın (sayı eski ve yeni kaplamaları birlikte sayar). `Zomboid\mods\` içindeki eski klasörü yedekleyin, sonra üzerine çıkarın. `mod.info` veya `README.txt` dosyalarını elle düzenlediyseniz araç sizin sürümünüzü korur ve ekleyeceği satırları listeler; pakete koyduğunuz diğer dosyalar değişmeden geri gelir.

Bunun yerine aynı Mod ID ile yeni bir paket başlatmayın: eski kaplamaları içermeyen bir zip eski klasörün yerini alır ve o araçlar kayıtlardan kaybolur.

## Yarı römork kaplaması yapmak

Aynı adımlar Semi'nin yarı römorkları için de geçerlidir: **Model** olarak `Tesla Semi 53ft Dry Van Trailer`, `Tesla Semi 28ft Dry Van Trailer` veya `Tesla Semi 40ft Container Trailer` seçin. Arabadan farkları şunlardır:

- 28 ft yarı römork ve 40 ft konteyner için Tesla Collection `42.23.0-0.28.0` veya üzeri gerekir. Daha eski sürümlerde bu iki gövde yoktur ve kaplamaları orada çalışmaz: paketi yayınladığınız yerde bunu belirtin.
- Yarı römorkun tek bir yüzeyi vardır, **Römork Boyası**, ve aksesuar takılamaz.
- **28 ft yarı römork**: yanların, önün, tavanın ve arka kapıların geniş düz panelleri boyanır. Metal kenarlar, alt ve üst çıtalar ve tabanın altındaki her şey, 53 ft olanda olduğu gibi fabrika hâlinde kalır.
- **40 ft konteyner**: dört köşe direği dâhil konteynerin tamamı boyanır; yalnızca altındaki şasi fabrika hâlinde kalır. Yan ve ön şablonlardaki sık dikey çizgiler duvarların oluklarıdır: doğrudan üzerlerinden çizin.
- Yarı römorkunuzun dünyada kendiliğinden çıkması için onu kendi tablosuna ekleyin: yazar kılavuzu, "[Semi and trailer](README.md#semi-and-trailer)".

## Sonraki adım

- Aracın dünyada kendiliğinden çıkmasını sağlamak (örneğin bir polis karakolu otoparkında): yazar kılavuzu, "[4. Putting the cars in the world](README.md#4-putting-the-cars-in-the-world)".
- Atölye'de yayınlamadan önce okuyun: "[5. Rules that keep saves safe](README.md#5-rules-that-keep-saves-safe)" ve "[6. Licence](README.md#6-licence)".
- Kaplama görünmüyor veya araç bir Tesla gibi davranmıyorsa: `console.txt` dosyasında `livery <id> refused` aratın; nedenleri yazar kılavuzunun 2. bölümünde listelenmiştir.
