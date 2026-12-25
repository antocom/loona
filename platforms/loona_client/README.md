# Loona per Windows e Android

Client Flutter per server Emby, con interfaccia adattiva per desktop,
telefono e telecomando Android TV / Fire TV.

## Sviluppo

Usare Flutter 3.35.7. Android richiede SDK 36, NDK 27.0.12077973 e
CMake 3.22.1. Windows richiede gli strumenti di sviluppo Visual Studio per
desktop.

```sh
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

Su Windows eseguire `flutter build windows --release`.
L’APK universale può essere installato anche sui dispositivi TV compatibili
con Android 7 o successivo, inclusi i Sony Bravia con Android TV 7.0 o
Google TV. Il workflow crea anche `Loona-Android-Bravia.apk` con le sole
architetture ARM a 32 e 64 bit per i televisori Bravia. Il pacchetto di test usa la firma di debug
predefinita. Per una distribuzione stabile serve una firma di rilascio coerente.

Il lettore usa media_kit. Preferisce la riproduzione diretta, tenta la
conversione Emby in caso di errore e permette di selezionare audio e
sottotitoli. Il pass-through audio è disponibile nel menu audio per le
uscite compatibili. La resa HDR e multicanale dipende dal dispositivo.
