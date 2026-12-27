# Memoran

Retrohenkinen muistutussovellus macOS:lle, ominaisuuksiltaan Applen Muistutusten kaltainen,
mutta tehtäville voi asettaa **alkamis- ja lopetusajan**, ja ne voidaan viedä **Kalenteriin**.

## Kääntäminen
    ./build.sh          # tuottaa build/Memoran.app
    open build/Memoran.app

Siirrä `build/Memoran.app` Ohjelmat-kansioon halutessasi.

### iPhone ja iPad
Ensimmäisellä kerralla: `cp Local.xcconfig.example Local.xcconfig` ja lisää siihen oma Team ID
(Xcode → Settings → Accounts). Tarvitaan myös XcodeGen: `brew install xcodegen`.

    ./build-ios.sh      # kääntää, allekirjoittaa ja asentaa kytkettyyn laitteeseen

Tai avaa `MemoraniOS.xcodeproj` Xcodessa (luodaan `project.yml`:stä komennolla `xcodegen generate`),
valitse laite ja paina ▶. Sama koodi (`Sources/Memoran`) on käytössä Macissa ja iOS:ssä;
iOS-käynnistys ja kuvake ovat kansiossa `Sources/MemoraniOS`.

- iPhonella listat → muistutukset → tiedot alalehtenä; iPadilla sivupalkki, lista ja tiedot vierekkäin.
- Pyyhkäisyt: oikealle = valmis / liputa, vasemmalle = poista / tiedot. Pitkä painallus = valikko.
- Ensimmäisellä kerralla: Asetukset → Yleiset → VPN ja laitehallinta → luota kehittäjään.
- Ilmaisella Apple ID -kehittäjätilillä asennus vanhenee 7 päivässä. **Automaattinen uusinta:**
  `cp Local.devices.example Local.devices` (lisää laitteiden UDID:t) ja `./install-renew-agent.sh`.
  Mac tarkistaa 8 tunnin välein ja uusii asennuksen, kun se vanhenee alle 2 vrk:ssa (laitteet samassa
  Wi-Fissä tai kaapelilla). Tila: `./renew-ios.sh --status`, loki `~/Library/Logs/Memoran-renew.log`,
  poisto `./install-renew-agent.sh --remove`.
- **Widget** (pieni / keskikokoinen / iso): valittu lista, isommissa lisäksi Tänään. Ympyrän napautus merkitsee
  valmiiksi, muu napautus avaa listan. Lista valitaan painamalla widgettiä pitkään → Muokkaa widgettiä.
  Widget lukee saman datan App Group -kansiosta (`group.fi.retromuistio.app`).
- Muistutukset tallentuvat laitekohtaisesti. Kalenteriin viedyt merkinnät näkyvät kaikilla laitteilla iCloudin kautta.

## Ominaisuudet
- Omat listat (väri, kuvake, järjestys raahaamalla) + älylistat: Tänään, Ajoitetut, Kaikki, Liputetut, Kalenterissa, Valmiit
- Päivämäärä, kellonaika, **lopetusaika** (pikakestot 15 min – 2 h) tai monipäiväinen päättymispäivä
- Hälytykset (macOS-ilmoitukset), toisto (päivittäin, arkisin, viikoittain, …)
- Prioriteetti, liputus, tunnisteet, alatehtävät, muistiinpanot, URL, haku
- **Näytä kalenterissa**: luo tapahtuman omaan "Memoran"-kalenteriin (iCloud → näkyy myös iPhonessa).
  Muokkaukset päivittyvät tapahtumaan; jos siirrät tapahtumaa Kalenterissa, aika päivittyy takaisin Memoraniin.
- Asetukset (⌘,): kohdekalenteri, oletuskesto, valmiiden käsittely kalenterissa, hälytykset tapahtumiin

Tiedot: `~/Library/Application Support/Memoran/memoran.json`
