# Kılavuz: siyah-beyaz bir polis Cybertruck'ı yapın

[English](TUTORIAL.md)

Bu adım adım anlatım, boş bir şablondan başlayıp arabayı oyunda görmenize kadar ilerler. Her alanın tüm kuralları [yazar kılavuzunda](README.md) yer alır; bu sayfa yalnızca akışı baştan sona bir kez gösterir.

![Sonuç: oyunda siyah-beyaz bir polis Cybertruck'ı, yanında fabrika çıkışı Cybertruck](tutorial/result.jpg)

## Gerekenler

- [Tesla Collection](https://steamcommunity.com/sharedfiles/filedetails/?id=3829501237) abone olunmuş Project Zomboid Build 42 (`42.22.2-0.16.0` veya üzeri).
- Katmanlı çalışan ve saydam PNG kaydedebilen bir görsel düzenleyici (Krita, GIMP, Photopea, Photoshop hepsi uygundur).
- Çizim yapmadan aracı denemek için beş örnek görünümü indirin
  ([sol](tutorial/sample/left.png), [sağ](tutorial/sample/right.png), [üst](tutorial/sample/top.png), [ön](tutorial/sample/front.png), [arka](tutorial/sample/rear.png)) ve doğrudan 3. adıma geçin.

## Adım 1: aracı seçin ve şablonları indirin

Aracı açın: <https://minidoracat.github.io/MinidoracatTeslaFor42/livery/>

Tarayıcınızda çalışır ve hiçbir şey yüklemez. Dil ile açık / koyu tema sağ üsttedir.

![Ekranda Adım 1](tutorial/tr/step1.png)

1. **Model**: `Tesla Cybertruck (Cyberbeast)` seçin.
2. **Taban Rengi (boyanmamış alanlar)**: `Stealth Siyah` seçin. Boyamadığınız her yer bu rengi alır; bu yüzden siyah-beyaz bir polis arabası için yalnızca beyaz kısımları boyamanız yeterlidir.
3. **Boya Yüzeyi**: `Parlak` seçin (Cybertruck varsayılan olarak `Paslanmaz Çelik` ile başlar).
4. **5 Çizim Şablonunu İndir (.zip)** düğmesine tıklayıp arşivi çıkarın. `cybertruck_template_left.png` ile sağ, üst, ön ve arka şablonları elde edersiniz.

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

## Adım 3: görselleri bırakın ve önizlemeyi kontrol edin

![Ekranda Adım 3](tutorial/tr/step3.png)

1. Beş PNG'yi birden **5 PNG dosyasını buraya birlikte bırakın** alanına sürükleyin (veya **Dosyaları Seç** düğmesine basıp seçin).
2. Her görsel dosya adına göre kendi yuvasına yerleşir. Bir yuva tek görsel de kabul eder: oraya sürükleyin veya o yuvanın **Göz At** düğmesine tıklayın.
3. Tavanda tepe lâmbası ve siren için **Tepe lâmbası ekle** kutusunu işaretleyin; altındaki **Lens renkleri** menüsünde **Kırmızı / mavi (polis)** kalabilir ya da **Kırmızı / kırmızı (itfaiye)** veya **Mavi / mavi (ambulans)** seçilebilir. Sonraki **Polis itme tamponu ekle** satırı ön tampona bir itme tamponu ekler (Cybertruck, Model 3, Model Y, Model X); bu örnekte işaretsiz bırakıyoruz. Model 3'te ayrıca **Taksi tepe tabelası ekle** de vardır.
4. Sağdaki önizleme kendiliğinden güncellenir. **3B Araç Önizleme** aracı gösterir: döndürmek için sürükleyin, yakınlaştırmak için fare tekerleğini kullanın. Parlak ve mat yüzeyler oyun içi görünüme yalnızca yaklaşık olarak benzer.
5. **Düz Doku**, oyunun kullandığı tüm kaplamayı düz açılmış hâlde gösterir. Bir parça yanlış yere oturmuşsa düzenleyicinizde düzeltip görseli yeniden bırakın.

## Adım 4: adlandırın ve indirin

![Ekranda Adım 4](tutorial/tr/step4.png)

1. **Oyun İçi Görünen Ad**: örneğin `Louisville Police` (telefon uygulamasında ve göstergede görünür).
2. **Kaplama ID Soneki**: örneğin `Patrol`.
3. **Mod ID**: örneğin `MyPoliceTesla`. Yalnızca ASCII harfler, rakamlar ve alt çizgi kullanın.
4. **Mod Adı (isteğe bağlı)**: örneğin `My Police Tesla`. Oyuncular bunu oyunun mod listesinde görür; boş bırakılırsa Mod ID kullanılır.
5. Alttaki kutu bu aracın oyundaki ID'sini gösterir: `Base.MyPoliceTesla_Cybertruck_Patrol`.
6. **Mod Paketini İndir (.zip)** düğmesine tıklayın.
7. Yeşil bir kutu nereye çıkaracağınızı söyler ve spawn için araç ID'sini tekrar gösterir.
8. Aynı pakete başka kaplamalar eklemek için (aynı araç veya başka bir araç) indirmeden önce **+ Pakete Başka Kaplama Ekle** düğmesine tıklayın: bu kaplama listeye eklenir, iki ad alanı temizlenir ve 1. adımdan bir sonrakini hazırlarsınız. Ardından **Mod Paketini İndir (.zip)** listeyi ve ekrandaki kaplamayı tek bir zip'e koyar.

Mod ID ve araç ID'leri yayınlandıktan sonra değiştirilemez: değiştirmek oyuncuların kayıtlı oyunlarındaki araçları başka araçlara dönüştürür. Doldurmadan önce karar verin.

## Adım 5: kurulum

Zip dosyasını `%USERPROFILE%\Zomboid\mods\` klasörüne çıkarın. Şöyle görünmelidir:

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

Kaplama paketi araçları kendiliğinden dünyaya yerleştirmez. Önce debug veya yönetici araç spawn menüsüyle bir tane oluşturun; araç ID'si `Base.MyPoliceTesla_Cybertruck_Patrol`.

![Dört yönden sonuç](tutorial/result.jpg)

Her yönüyle bir Cybertruck'tır: batarya, şarj, gösterge, telefon uygulaması ve yükseltmeler fabrika aracındaki gibi çalışır, yalnızca görünüm değişir. Tepe lâmbasını ve sireni açıp kapatmak için V tuşuyla radyal menüyü açın.

## Daha sonra: aynı pakete kaplama ekleyin

Zip dosyasını saklayın. Başka bir gün içine yeni araçlar eklemek için:

![Daha önce yaptığınız pakete ekleme](tutorial/tr/step7.png)

1. Aracı açın ve hiçbir şey eklemeden önce eski zip'i **Zaten bir kaplama paketiniz var mı? Eklemeye devam etmek için .zip dosyasını buraya bırakın** üzerine sürükleyin (veya **.zip Seç** düğmesine tıklayın).
2. Oyuncuların kayıtlarındaki araçların ID'lerini koruması için Mod ID eski paketin ID'sine kilitlenir. **Paketi Temizle** kilidi açar.
3. Eski kaplamalar listede en üstte yer alır ve zip'in adıyla "dosyasından yüklendi" şeklinde işaretlenir. Tek tek kaldırılamazlar: kaldırılırlarsa kayıtlardaki araçları başka araçlara dönüşür.
4. Yeni kaplamayı yapın (1'den 4'e kadar adımlar) ve **Mod Paketini İndir (.zip)** düğmesine tıklayın. `Zomboid\mods\` içindeki eski klasörün üzerine çıkarın. `mod.info` veya `README.txt` dosyalarını elle düzenlediyseniz araç sizin sürümünüzü korur ve ekleyeceği satırları listeler; pakete koyduğunuz diğer dosyalar değişmeden geri gelir.

## Sonraki adım

- Aracın dünyada kendiliğinden çıkmasını sağlamak (örneğin bir polis karakolu otoparkında): yazar kılavuzu, "[4. Putting the cars in the world](README.md#4-putting-the-cars-in-the-world)".
- Atölye'de yayınlamadan önce okuyun: "[5. Rules that keep saves safe](README.md#5-rules-that-keep-saves-safe)" ve "[6. Licence](README.md#6-licence)".
- Kaplama görünmüyor veya araç bir Tesla gibi davranmıyorsa: `console.txt` dosyasında `livery <id> refused` aratın; nedenleri yazar kılavuzunun 2. bölümünde listelenmiştir.
