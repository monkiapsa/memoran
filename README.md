# Muistio

Retrohenkinen muistutussovellus macOS:lle, ominaisuuksiltaan Applen Muistutusten kaltainen,
mutta tehtäville voi asettaa **alkamis- ja lopetusajan**, ja ne voidaan viedä **Kalenteriin**.

## Kääntäminen
    ./build.sh          # tuottaa build/Muistio.app
    open build/Muistio.app

Siirrä `build/Muistio.app` Ohjelmat-kansioon halutessasi.

### iPhone ja iPad
Ensimmäisellä kerralla: `cp Local.xcconfig.example Local.xcconfig` ja lisää siihen oma Team ID
(Xcode → Settings → Accounts). Tarvitaan myös XcodeGen: `brew install xcodegen`.

    ./build-ios.sh      # kääntää, allekirjoittaa ja asentaa kytkettyyn laitteeseen

Tai avaa `MuistioiOS.xcodeproj` Xcodessa (luodaan `project.yml`:stä komennolla `xcodegen generate`),
valitse laite ja paina ▶. Sama koodi (`Sources/Muistio`) on käytössä Macissa ja iOS:ssä;
iOS-käynnistys ja kuvake ovat kansiossa `Sources/MuistioiOS`.

- iPhonella listat → muistutukset → tiedot alalehtenä; iPadilla sivupalkki, lista ja tiedot vierekkäin.
- Pyyhkäisyt: oikealle = valmis / liputa, vasemmalle = poista / tiedot. Pitkä painallus = valikko.
- Ensimmäisellä kerralla: Asetukset → Yleiset → VPN ja laitehallinta → luota kehittäjään.
- Ilmaisella Apple ID -kehittäjätilillä asennus vanhenee 7 päivässä → aja `./build-ios.sh` uudelleen.
- Muistutukset tallentuvat laitekohtaisesti. Kalenteriin viedyt merkinnät näkyvät kaikilla laitteilla iCloudin kautta.

## Ominaisuudet
- Omat listat (väri, kuvake, järjestys raahaamalla) + älylistat: Tänään, Ajoitetut, Kaikki, Liputetut, Kalenterissa, Valmiit
- Päivämäärä, kellonaika, **lopetusaika** (pikakestot 15 min – 2 h) tai monipäiväinen päättymispäivä
- Hälytykset (macOS-ilmoitukset), toisto (päivittäin, arkisin, viikoittain, …)
- Prioriteetti, liputus, tunnisteet, alatehtävät, muistiinpanot, URL, haku
- **Näytä kalenterissa**: luo tapahtuman omaan "Muistio"-kalenteriin (iCloud → näkyy myös iPhonessa).
  Muokkaukset päivittyvät tapahtumaan; jos siirrät tapahtumaa Kalenterissa, aika päivittyy takaisin Muistioon.
- Asetukset (⌘,): kohdekalenteri, oletuskesto, valmiiden käsittely kalenterissa, hälytykset tapahtumiin

Tiedot: `~/Library/Application Support/Muistio/muistio.json`
