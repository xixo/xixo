# Changelog

## [0.64.0](https://github.com/xixo/xixo/compare/server-v0.63.0...server-v0.64.0) (2027-01-02)


### Features

* a long video analyzed earlier gets its ten minute frames without a new analysis ([9e7620f](https://github.com/xixo/xixo/commit/9e7620f5703b32f288a8707d1c1be3e7cd9e82eb))
* **ios:** a release sends the phone app to TestFlight ([ae685a8](https://github.com/xixo/xixo/commit/ae685a8d68ad5eace51d18342e2efdf5d7646899))


### Documentation

* **ios:** the TestFlight job reads its values from the repository or the environment ([a32caaa](https://github.com/xixo/xixo/commit/a32caaad205f6e3724f54d3a49e5c5aeb8438a42))

## [0.63.0](https://github.com/xixo/xixo/compare/server-v0.62.0...server-v0.63.0) (2027-01-02)


### Features

* a long video keeps one frame every ten minutes ([9e47cf3](https://github.com/xixo/xixo/commit/9e47cf3656aad274043beeaa9b7f6e95a8d50444))
* a machine a person linked up is theirs, and an administrator only sees and removes it ([e9a2779](https://github.com/xixo/xixo/commit/e9a2779d596093244eb49417bcf9c2ae1f23a7e1))
* a movie's page opens on a row of its poster and frames from the film ([36a4591](https://github.com/xixo/xixo/commit/36a45917e65120b9d6f32bbe1f2a44d52694c171))
* anyone signed in links up a machine with the code it shows ([7959c80](https://github.com/xixo/xixo/commit/7959c800c1fa8c0ad47ed759cccfaa8a25f986a5))
* **ios:** a movie's page has a larger title and one block of information ([0e173eb](https://github.com/xixo/xixo/commit/0e173ebbf5cf660467f45718a4c5e46030d612dd))
* the person who linked a machine renames and removes it ([9f4c52a](https://github.com/xixo/xixo/commit/9f4c52a1e44ff5d4240a74e5bac3f9281220eabc))
* **web:** the page that approves a machine is the code and one button ([65eaddf](https://github.com/xixo/xixo/commit/65eaddff21745f3e9e00d47f234e00e3ee03048b))
* xixo is dark everywhere, whatever the system is set to ([235d68f](https://github.com/xixo/xixo/commit/235d68f66cde982d0fd5d717c6360eead55fba8e))


### Fixes

* an email in a grid is a tile like everything else ([527cacb](https://github.com/xixo/xixo/commit/527cacbe35095905b0011aa0cf2adb515a20dfcf))
* the link-up approval call is formatted ([532d005](https://github.com/xixo/xixo/commit/532d0053c2ea54cf38d717ac7533291fe1bb0577))
* the link-up test expects the code the approval now sends ([851abe6](https://github.com/xixo/xixo/commit/851abe66c6f8fdfc025642a67c449b5cf5d7e85b))

## [0.62.0](https://github.com/xixo/xixo/compare/server-v0.61.0...server-v0.62.0) (2027-01-02)


### Features

* a bucket's check reports CORS rules that keep a browser out ([08a52d8](https://github.com/xixo/xixo/commit/08a52d81daf45c791ec0afb7820913f526cea54b)), refs [#158](https://github.com/xixo/xixo/issues/158)
* a large file goes to object storage in parts, from the browser ([8573f64](https://github.com/xixo/xixo/commit/8573f6484b793ddcc0bd2a58cb8652c25f992eb3)), refs [#158](https://github.com/xixo/xixo/issues/158)
* **ios:** a file over 4.9 GB goes from the phone to object storage in parts ([9b2aaaa](https://github.com/xixo/xixo/commit/9b2aaaa80c2091a30edec7faa989458d2592159a)), refs [#158](https://github.com/xixo/xixo/issues/158)
* **ios:** a TV shows the title and poster of the video it plays ([cfa56c1](https://github.com/xixo/xixo/commit/cfa56c184615819a00204a84411e4c4e6c91f5df))
* **ios:** an empty xixo opens on a Welcome screen ([c0d0a96](https://github.com/xixo/xixo/commit/c0d0a9655ce9746c47452302fbeefc4efe9df174))
* **web:** an empty xixo opens on a Welcome screen ([db4ad3e](https://github.com/xixo/xixo/commit/db4ad3e1d8ceeedbfb541069162b71de2a94637f))


### Fixes

* a video indexed before its machine cut smaller sizes is read again ([2c8110d](https://github.com/xixo/xixo/commit/2c8110d68f7555a674185ae149aa02391dfddf32))
* an invite link asks for a name first, then signs the person in ([fa8be10](https://github.com/xixo/xixo/commit/fa8be10e4a261c75cf8a14ef66f77bb237165e14)), refs [#151](https://github.com/xixo/xixo/issues/151)
* an invite link shows the same page to a person who has a xixo ([081febb](https://github.com/xixo/xixo/commit/081febbf89287881c705c6b4715bf0bd7b738076)), refs [#151](https://github.com/xixo/xixo/issues/151)
* giving up an upload cannot dodge the storage limit, and CORS rules no longer mark storage as down ([4236abb](https://github.com/xixo/xixo/commit/4236abb3d1826b027f36fd655f4440d198f673a7)), refs [#158](https://github.com/xixo/xixo/issues/158)
* **ios:** the phone sends parts three at a time and gives up an upload that was cancelled ([ba28b8f](https://github.com/xixo/xixo/commit/ba28b8fc5b53b486611831b960c395f926b31c45)), refs [#158](https://github.com/xixo/xixo/issues/158)
* **ios:** the Welcome screen shows on a new xixo, and linking up offers the administrator step ([72af927](https://github.com/xixo/xixo/commit/72af9279be9d79d325636f5f39e096c22b790c12))
* on a wide screen a day's pictures and email share one grid ([b55ab6e](https://github.com/xixo/xixo/commit/b55ab6ed71930b04e79b0305d4149ef424479d65))
* the front door's forms send their origin, so a browser can submit them ([db26ac1](https://github.com/xixo/xixo/commit/db26ac17985fc8029f688f4086da3191b9e2d01c)), refs [#151](https://github.com/xixo/xixo/issues/151)
* the grid view is one grid, with no day headings ([949bf9e](https://github.com/xixo/xixo/commit/949bf9e7b11c3738452700321762b6fa114b28d9))
* the invite page is the address a person picks ([81fca1b](https://github.com/xixo/xixo/commit/81fca1bce2ddf86d1baa06a4377b291db4826047)), refs [#151](https://github.com/xixo/xixo/issues/151)
* the invite page test reads the new form ([cad9e35](https://github.com/xixo/xixo/commit/cad9e35bca758f7626582b1b23c537eca829643f))


### Refactoring

* **ios:** an album's page and a movie's page share one header ([5e321fa](https://github.com/xixo/xixo/commit/5e321fadef7a9c5398e3c53006653ee39abe4a4c))

## [0.61.0](https://github.com/xixo/xixo/compare/server-v0.60.0...server-v0.61.0) (2027-01-02)


### Features

* a person creates their own xixo at the front door, with an invite code ([5658ba1](https://github.com/xixo/xixo/commit/5658ba18695bfb0feae3c302bc9f784d791ff40d)), refs [#151](https://github.com/xixo/xixo/issues/151)
* a video on a machine plays at the size the connection can carry ([e928df6](https://github.com/xixo/xixo/commit/e928df6bfcaedbfa67a91671f57c9ca5330bf8fe))
* **ios:** a movie's poster fills the top of its page ([9c70cf2](https://github.com/xixo/xixo/commit/9c70cf2af2e5c9df7fa5979df19bda2f3aecb14d))
* **ios:** a tap on a movie's poster shows it full screen ([06dbd93](https://github.com/xixo/xixo/commit/06dbd93c2b099ede3556c725424bf03a0e54c2eb))
* **ios:** a video picks up where it stopped, and a movie's page is laid out like an album's ([cc888d7](https://github.com/xixo/xixo/commit/cc888d76b2893cce1b480877cf46eb84266c6a69))
* **ios:** the video player has its own controls, one Play on button, and a quality choice ([ee5baf1](https://github.com/xixo/xixo/commit/ee5baf1b45c5e603dafea6fc48c48d09a6b3ccef))
* **link:** a video is cut at a smaller size when xixo asks for one ([f10d3e4](https://github.com/xixo/xixo/commit/f10d3e458274364b00d8bc5b75098813dca2d740))
* xixo remembers how far each person has watched a video ([0cec1e7](https://github.com/xixo/xixo/commit/0cec1e7fe39cb6a55a7012fbeaeed6221264569a))


### Fixes

* a link with an invite code fills in the form at the front door ([b31a4c5](https://github.com/xixo/xixo/commit/b31a4c52cc8ec8ebcddc96f17f97c6851af1dff8)), refs [#151](https://github.com/xixo/xixo/issues/151)
* **ios:** a TV on AirPlay plays a video from a link it can open itself ([1803144](https://github.com/xixo/xixo/commit/1803144f1da36381d09171eeac6a4af7848a8fdf))
* **ios:** the TestFlight script stops early when the upload cannot work ([1b559a0](https://github.com/xixo/xixo/commit/1b559a00529117b07def552e3cf1d34cd8aae5dc))
* xixo runs on masks 0.32 and masks-client 0.23 ([6a6596c](https://github.com/xixo/xixo/commit/6a6596c3f941f3befa93ca8d59da0581f1385909))

## [0.60.0](https://github.com/xixo/xixo/compare/server-v0.59.0...server-v0.60.0) (2027-01-01)


### Features

* **email:** the Email page shows cards when cards are chosen, and the sync offer is gone ([fe1c093](https://github.com/xixo/xixo/commit/fe1c093db387f4feb0c1b762065c1cc4e7c953ca))
* the app signs in first, and each xixo keeps its own phone settings ([4347770](https://github.com/xixo/xixo/commit/4347770324ea0fb5c26b287ac411691bc0a18a81)), refs [#151](https://github.com/xixo/xixo/issues/151)


### Fixes

* **email:** a message fits the screen, runs edge to edge, and shows images from an icon ([be379dd](https://github.com/xixo/xixo/commit/be379dd5d932bfa68c0863120319d54eea53f0cc))

## [0.59.0](https://github.com/xixo/xixo/compare/server-v0.58.0...server-v0.59.0) (2027-01-01)


### Features

* files in direct object storage are read from the bucket ([bcd5f6c](https://github.com/xixo/xixo/commit/bcd5f6c352e34207b5b5527cd89cab7e5f0495f6)), refs [#158](https://github.com/xixo/xixo/issues/158)
* **ios:** one script sends a build to TestFlight ([b5433dc](https://github.com/xixo/xixo/commit/b5433dc979968c2a388cc0da85eb9c8bf06fc274))
* **ios:** the app sends the error reports the share sheet could not ([41782fd](https://github.com/xixo/xixo/commit/41782fd05a628ea1ff357511b651fe7f10cd610a))
* **ios:** the phone sends an upload straight to object storage ([1ef4bde](https://github.com/xixo/xixo/commit/1ef4bde150998379f3000ecef96df441df090559)), refs [#158](https://github.com/xixo/xixo/issues/158)
* the app holds several sign-ins and switches between xixos ([a641d19](https://github.com/xixo/xixo/commit/a641d19af392aee22e4e27da0bd76176ddde6fba)), refs [#151](https://github.com/xixo/xixo/issues/151)
* the browser sends an upload straight to object storage ([f646d2c](https://github.com/xixo/xixo/commit/f646d2c988d2b86278eddb24b69e2e3a5f0879bf)), refs [#158](https://github.com/xixo/xixo/issues/158)


### Fixes

* a grid is two tiles across on a phone ([7c7c9c4](https://github.com/xixo/xixo/commit/7c7c9c4b9a3dbb47854beb8ed474b0775940b6b8))
* a message fits the screen, and email in a grid is full width ([fbdf444](https://github.com/xixo/xixo/commit/fbdf44403eff73fcadce6a2d4da9b5809178697e))
* **ios:** the app icon has no transparency channel ([9f8363b](https://github.com/xixo/xixo/commit/9f8363bd313391b0fe5d04b127d93da405b635a1))
* **ios:** the TestFlight script leaves its temporary folder before removing it ([0b13460](https://github.com/xixo/xixo/commit/0b13460620b5cb7cd5d3eadc58689629212aee2f))
* the browser takes the ordinary upload path on a server without direct uploads ([075064a](https://github.com/xixo/xixo/commit/075064adad45a6aa6914d151131961a1e230b7ae)), refs [#158](https://github.com/xixo/xixo/issues/158)

## [0.58.0](https://github.com/xixo/xixo/compare/server-v0.57.1...server-v0.58.0) (2027-01-01)


### Features

* email has a card of its own in grid view ([15cf828](https://github.com/xixo/xixo/commit/15cf8281416c69368c95737bc3ff47b9799b72b7))

## [0.57.1](https://github.com/xixo/xixo/compare/server-v0.57.0...server-v0.57.1) (2027-01-01)


### Fixes

* email in a grid is a row, and a wide message fits the screen ([2f30c17](https://github.com/xixo/xixo/commit/2f30c172406dffb5d6e59560a4d0c8aa22632e30))

## [0.57.0](https://github.com/xixo/xixo/compare/server-v0.56.0...server-v0.57.0) (2027-01-01)


### Features

* a tenant can be deleted, from the account screen or by whoever runs the server ([8f42114](https://github.com/xixo/xixo/commit/8f42114809df787f45d751a0878912a41b86458c))
* refreshing the Email page checks each mailbox for new mail ([a2ff5b3](https://github.com/xixo/xixo/commit/a2ff5b37de4954b05d6f117dc46699e06d6b30bd))


### Fixes

* a sender's page lists each message, and the inbox keeps its place when you come back ([0d31971](https://github.com/xixo/xixo/commit/0d319717f0b2f7883e1ec439fb3e98b6a482fb30))
* bulk mail is decided by its list headers, and the inbox holds up when things go wrong ([cc8234b](https://github.com/xixo/xixo/commit/cc8234b69afafed0aacfb5807be3f59cd1a35b88))
* **ios:** the delete confirmation's field no longer looks filled in ([413c877](https://github.com/xixo/xixo/commit/413c877f8bb50c86881eecd0029e95b0532c6daa))

## [0.56.0](https://github.com/xixo/xixo/compare/server-v0.55.0...server-v0.56.0) (2026-12-31)


### Features

* a declared resource can be locked and hold a limit, so each tenant gets object storage of its own ([9c2f2a2](https://github.com/xixo/xixo/commit/9c2f2a24bda8db12dfa3e7da9fee5e39b79cc238))
* **ios:** the phone app signs in to a shared service with one sheet ([5fc5d80](https://github.com/xixo/xixo/commit/5fc5d80ec05dc8318c98a618158558c674f094c8))
* the inbox groups itself, with personal mail first and bulk mail bundled by sender ([5f8b355](https://github.com/xixo/xixo/commit/5f8b3557a626a740f73b190d850f7760dbb78a0a))
* the web and phone apps show how full a limited resource is, and offer no change to a locked one ([69d9776](https://github.com/xixo/xixo/commit/69d9776d2990afcea5b33fbd551613ddda6488a1))


### Fixes

* email is always a list, and an email card among other things is readable ([bb29dd8](https://github.com/xixo/xixo/commit/bb29dd821ad6699000cb87e5648d6955eafd9dca))

## [0.55.0](https://github.com/xixo/xixo/compare/server-v0.54.0...server-v0.55.0) (2026-12-31)


### Features

* email has its own page, with the people who write and a page for each sender ([dea6ee9](https://github.com/xixo/xixo/commit/dea6ee939a821bfcfe8b1c1819285b1fa7298b98))
* xixo runs on masks 0.31, and the front door is on ([06753a9](https://github.com/xixo/xixo/commit/06753a9966972960e9f7e743e209bff21b92cbd3))


### Fixes

* the sign-in pages keep a side margin and one left edge on a phone ([a3e1aec](https://github.com/xixo/xixo/commit/a3e1aec1747569d3e90d9bd189bc38ef785c04d2))

## [0.54.0](https://github.com/xixo/xixo/compare/server-v0.53.0...server-v0.54.0) (2026-12-31)


### Features

* masks pages wear a xixo stylesheet ([fa98ecb](https://github.com/xixo/xixo/commit/fa98ecb3db6c69996a2ae8e95dc4eaaec7b7fc24))


### Fixes

* a mailbox syncs every 15 minutes without anyone choosing a schedule ([f75601a](https://github.com/xixo/xixo/commit/f75601a7f2dfceb65cb60de136d5e090c058e7df))

## [0.53.0](https://github.com/xixo/xixo/compare/server-v0.52.0...server-v0.53.0) (2026-12-31)


### Features

* a cover in an artist's row opens that album ([3e2bf25](https://github.com/xixo/xixo/commit/3e2bf25cc5fd376c3225a975bec513e135d6f13a))
* a personal mailbox with no storage of its own gets one on the server ([9cbc0d8](https://github.com/xixo/xixo/commit/9cbc0d821a4088fbb83f7262fe05b3778efdcb61))
* a tenant can be created while xixo runs ([4ec2e94](https://github.com/xixo/xixo/commit/4ec2e9462b9bd768fda80d70d71d33a738815e58))
* album tiles share one height, and an album's page puts its name on the cover ([2fd2b02](https://github.com/xixo/xixo/commit/2fd2b022d57adde2d1c5d78b4693049bbb998f15))
* an album's cover runs the full width of the phone screen ([7486bc7](https://github.com/xixo/xixo/commit/7486bc7147a7ba8766a1c3e860bb1a65b13ddc71))
* an artist's page lists albums before songs ([1ce7adb](https://github.com/xixo/xixo/commit/1ce7adbb028db81089e8a37ea9598c245b7e9aff))
* Music has a find field that filters artists and albums as you type ([33877c0](https://github.com/xixo/xixo/commit/33877c0ff76e4b20db801a6ab52c3d04d7ba8abf))
* several tenants behind one masks share one connection to it ([3b49448](https://github.com/xixo/xixo/commit/3b49448349ab1f3a1b801bb9f0b5cfe722dfdd5f))
* several tenants can sign in through one shared masks, each as an organization ([c732db7](https://github.com/xixo/xixo/commit/c732db72a6cbe55210637940b1253e78e57bd217))
* tenants on one masks get a front door, and the phone app signs in through it ([45b85d3](https://github.com/xixo/xixo/commit/45b85d3c492aff309db0407dfbef14ee1730dfec)), refs [#149](https://github.com/xixo/xixo/issues/149) [#150](https://github.com/xixo/xixo/issues/150) [#151](https://github.com/xixo/xixo/issues/151)
* the built-in masks wears xixo's color and logo, and the shared service signs people in by its address ([5f411cc](https://github.com/xixo/xixo/commit/5f411cc8986a21e2c60c1c90d02900abb2255902))
* the music library opens on what you played and added last, and every album has a cover ([9afa64d](https://github.com/xixo/xixo/commit/9afa64d383e57ddce4a5089ac6565f6dce8cf95b))


### Fixes

* a failed cover download is tried again, and one bad message or album no longer stops the rest ([cf00e61](https://github.com/xixo/xixo/commit/cf00e614fc70b1931688f8e01183b9aeb7c9b937))
* a launch with no connection keeps the saved places in the logo sheet ([1fb2ffe](https://github.com/xixo/xixo/commit/1fb2ffed9b010122ca7051d37d69492bf2b84829))
* albums by several artists, or credited under a longer name, match on MusicBrainz ([d1b8480](https://github.com/xixo/xixo/commit/d1b84809425a97468fd58de3c24b77e235c0fae3))
* an album whose cover shows its title has no second title below it ([5ebffb7](https://github.com/xixo/xixo/commit/5ebffb79188e0a5dcb535e2ae75bfd743281a327))
* more albums get a cover, and an artist's picture is a real cover first ([c1d77ea](https://github.com/xixo/xixo/commit/c1d77eaf2c9e4b3698e484d6ba4b9abb1a8fcd89))
* one tenant that fails a recurring job does not stop the tenants after it ([9d076e4](https://github.com/xixo/xixo/commit/9d076e4abdd2a391e6e49dad89fc3382411affdc))
* the email list no longer reads every analysis to count threads and leave out questions ([0029e81](https://github.com/xixo/xixo/commit/0029e8135dd2f234e20e398b6c63ad2edfa3068d))
* the front door reads a person's tenants fresh, and the phone app lists only tenants that exist ([f2bea28](https://github.com/xixo/xixo/commit/f2bea28bd36d821357a3845cb06048af08b5996b))
* the front door redirect no longer fails the Ruby scan ([02bff09](https://github.com/xixo/xixo/commit/02bff09c62aa8304b3f2d3b684849f0e6f163b26))
* the letters at the side stay beside the album grid, and an artist's covers are square ([ce915c0](https://github.com/xixo/xixo/commit/ce915c0c022532a783edfb4414c72a06551054ce))
* the mail copy job signs in once per mailbox and only when storage can take a copy ([6526498](https://github.com/xixo/xixo/commit/65264987b89d7826929ee2b03bb70f635a8f8c62))

## [0.52.0](https://github.com/xixo/xixo/compare/server-v0.51.0...server-v0.52.0) (2026-12-30)


### Features

* a song or an album can play next or join the end of the queue ([62ed9b7](https://github.com/xixo/xixo/commit/62ed9b7976687b7198da52fd18f4bf8f60c3336c))
* **ios:** the browser fills the screen and has one bar at the bottom ([b324030](https://github.com/xixo/xixo/commit/b324030e9f9595dc334641c6a3b541ae1069f2e9))
* the logo opens one sheet that holds the places, the filters, and the account ([24bda25](https://github.com/xixo/xixo/commit/24bda25fa821cbba6690d193b89824cc08507419))
* the places in the logo sheet are plain rows with one accent color ([7e8da56](https://github.com/xixo/xixo/commit/7e8da566b4e4736c22df7ec7182b43dc6a405827))
* xixo keeps a copy of each email in storage and opens it from there ([58872cf](https://github.com/xixo/xixo/commit/58872cf739df4f5493d8d45fa265e1aa86701edd))


### Fixes

* nokogiri 1.19.8 closes the advisories that fail the Ruby scan ([ead03c2](https://github.com/xixo/xixo/commit/ead03c2cce0c52b3b06d6df62bf63896dffc8e9c))
* the places in the logo sheet hold their spot while the counts load ([54cc209](https://github.com/xixo/xixo/commit/54cc209fb981fd155e13049564823469ba06b7c6))


### Refactoring

* xixo follows the smaller masks Rails client ([b197775](https://github.com/xixo/xixo/commit/b1977758dee9712b5fb2ae21d2a2d7437e72916c))

## [0.51.0](https://github.com/xixo/xixo/compare/server-v0.50.0...server-v0.51.0) (2026-12-27)


### Features

* a video with a picture a phone cannot play is converted to H.264 as it plays ([6a2bacc](https://github.com/xixo/xixo/commit/6a2bacc7217c282713bd2d88be16575a1b0423ad))


### Fixes

* a converted part starts on its own first frame, and four more faults from review ([af714aa](https://github.com/xixo/xixo/commit/af714aa9e46dd15c1e511e9277c37bd60239f575))
* **deps:** bootsnap, css_parser, and rdoc move past three new advisories ([701ddd0](https://github.com/xixo/xixo/commit/701ddd0bf07f6232798e02bf7c06c6c902519adf))
* **link:** a Mac says it converts pictures, and the probe names the stream that is cut ([fa97736](https://github.com/xixo/xixo/commit/fa97736e95973c150406062d7aaba4e30a15d3eb))

## [0.50.0](https://github.com/xixo/xixo/compare/server-v0.49.0...server-v0.50.0) (2026-12-22)


### Features

* a saved podcast episode opens as the episode everywhere ([0665957](https://github.com/xixo/xixo/commit/066595724467bb8e6b6b3b7a589e547061460c79))


### Fixes

* **web:** a failed check says what is wrong in plain words ([f8d6c8d](https://github.com/xixo/xixo/commit/f8d6c8ddf6bcbdcaa809692a5fc0d56cd97da941))

## [0.49.0](https://github.com/xixo/xixo/compare/server-v0.48.1...server-v0.49.0) (2026-12-22)


### Features

* a saved podcast episode in the catalog shows its show's cover and opens as an episode ([bb6085e](https://github.com/xixo/xixo/commit/bb6085e738303283e3ab192ff195a37736dc1683))
* a video plays on a Chromecast from the phone ([703dd55](https://github.com/xixo/xixo/commit/703dd55adfbdd44865e1ce2e1fe558dc2f6d9cf7))
* the web plays movies and episodes on the page, in parts when the file needs them ([f561e3d](https://github.com/xixo/xixo/commit/f561e3ddbd7dd3b8f1fe4e8ce9c253ca0dd6441a))
* the web plays music and video on a TV or a speaker ([6b3f16d](https://github.com/xixo/xixo/commit/6b3f16d354994bc910abb3539a497816d322c737))


### Fixes

* **ios:** Play on a movie or a show starts the video ([8e92823](https://github.com/xixo/xixo/commit/8e92823bca4a676ec8e234cbcd0946d4076b7251))

## [0.48.1](https://github.com/xixo/xixo/compare/server-v0.48.0...server-v0.48.1) (2026-12-22)


### Fixes

* a form sent to a model server on a machine is cleared once the server answers ([75f990b](https://github.com/xixo/xixo/commit/75f990b02ef3156aded255b94fc3e9815fab97d2))
* a read the player drops no longer ends the machine's connection to xixo ([810864c](https://github.com/xixo/xixo/commit/810864c182a5e3da30268eb356341ea69b1f3f19))
* **ios:** a video that does not open in a minute says so and is reported as a problem ([ca04381](https://github.com/xixo/xixo/commit/ca04381f014e3aae8fc9f8ce58239aaab37d78a8))

## [0.48.0](https://github.com/xixo/xixo/compare/server-v0.47.0...server-v0.48.0) (2026-12-21)


### Features

* a linked Mac keeps your Messages and call history in xixo, where only you see them ([d12a30c](https://github.com/xixo/xixo/commit/d12a30caeb6b4b22c486efef53ac06aea77202a1)), refs [#124](https://github.com/xixo/xixo/issues/124)
* **ios:** Keep in the Browser saves the page on screen as a PDF and a web archive ([a45189d](https://github.com/xixo/xixo/commit/a45189d06f1f8d375021cd04933d30bc5ea14040))
* **ios:** the Browser blocks trackers, counts them, and erases a session in one tap ([ba57965](https://github.com/xixo/xixo/commit/ba57965d1f8b229c6d7bd9e124626579bfbf50a7))
* **ios:** the phone app has a Browser, with an address field that also searches ([0b84590](https://github.com/xixo/xixo/commit/0b845906955bd1b59f2cc27cf219a0045595fb76))
* Keep my Messages and Keep my call history are switches when you link up a Mac ([fd45aa2](https://github.com/xixo/xixo/commit/fd45aa2ff3dbc7a4559a55a13d2bc9540d702846)), refs [#124](https://github.com/xixo/xixo/issues/124)


### Fixes

* the xx menu on a wide screen puts Filters, Ask, Resources, Settings, and the account in one row ([c23026e](https://github.com/xixo/xixo/commit/c23026e6a0da82b532071d020af3017a080c8e9f))


### Refactoring

* a file read from a machine and a part cut on one stream through the same class ([ebf55ce](https://github.com/xixo/xixo/commit/ebf55ce39042ebc93d54594c1e68554585a5a323))
* **ios:** the phone drops the snapshot operation that Keep no longer calls ([e71096b](https://github.com/xixo/xixo/commit/e71096bc3cc1be94bc72d15a103e7658f5157c1b))

## [0.47.0](https://github.com/xixo/xixo/compare/server-v0.46.0...server-v0.47.0) (2026-12-21)


### Features

* the phone plays Matroska and other videos it cannot open, in parts cut on the machine as they play ([90b8ce4](https://github.com/xixo/xixo/commit/90b8ce44697092a67805435f3efd62ba5fc4625c))


### Fixes

* a part of a video streams as it is cut, and a part the player drops stops on the machine ([daa40cc](https://github.com/xixo/xixo/commit/daa40cc8c8b19c0317c9afaed73b2c77cb8ec42a))
* a video played in parts uses its default sound track, is sent from disk, and plays on a phone ahead of its server ([a5b4f11](https://github.com/xixo/xixo/commit/a5b4f11b4630cac8956c3b5192b173a5c7627e5c))


### Refactoring

* **ios:** the phone app no longer reads Hacker News ([7d9e931](https://github.com/xixo/xixo/commit/7d9e93165b4c034823d5f61ec0c570266391f6d3))

## [0.46.0](https://github.com/xixo/xixo/compare/server-v0.45.0...server-v0.46.0) (2026-12-21)


### Features

* **ios:** the phone app opens links in its own browser and reads Hacker News ([325e931](https://github.com/xixo/xixo/commit/325e931567d1212a416d1ca7b03b7c8180941482)), refs [#131](https://github.com/xixo/xixo/issues/131)
* Watch lists the movies and TV shows in the catalog, with posters, cast, and episodes from TVmaze and Wikidata ([27f5ba9](https://github.com/xixo/xixo/commit/27f5ba99379bc2395aac67119a2e241a428b3e3c)), refs [#121](https://github.com/xixo/xixo/issues/121)

## [0.45.0](https://github.com/xixo/xixo/compare/server-v0.44.1...server-v0.45.0) (2026-12-21)


### Features

* Email is a page of its own, and a message opens in a reader that holds back remote images ([32af364](https://github.com/xixo/xixo/commit/32af364381eb58776d44514e3fa30ef692c916de)), refs [#119](https://github.com/xixo/xixo/issues/119)
* xixo counts what each person plays, and Music shows them their plays beside what was added ([11833f2](https://github.com/xixo/xixo/commit/11833f218c9f2f1e6ab93efac9f37c4c54dc2447)), refs [#123](https://github.com/xixo/xixo/issues/123)


### Fixes

* an Ask that says to search the web goes to the web, and the web lookup crawls a named site ([4d0037f](https://github.com/xixo/xixo/commit/4d0037fe5322f3b80586585f1d4c5d9704e68736))
* Follow keeps the list of shows open and changes to Following ([609fd5a](https://github.com/xixo/xixo/commit/609fd5a519380cb67012dc009281a1fe89dca86c))
* **ios:** the email reader runs its web view on the main actor ([1dd0f6d](https://github.com/xixo/xixo/commit/1dd0f6d43cac3698dfda43e8733fbdd7753a3568))
* **server:** the server starts without warning that the slice counts' when field hides a built-in method ([b7649d1](https://github.com/xixo/xixo/commit/b7649d15a814f140b78d8d82ad9ca345a0c99750))

## [0.44.1](https://github.com/xixo/xixo/compare/server-v0.44.0...server-v0.44.1) (2026-12-21)


### Fixes

* an Ask that names a site or asks for the web goes to the web when the catalog cites nothing ([987696c](https://github.com/xixo/xixo/commit/987696c64ea8d3eb03b6cf64ffe6dbec69da5c61))

## [0.44.0](https://github.com/xixo/xixo/compare/server-v0.43.0...server-v0.44.0) (2026-12-20)


### Features

* Podcasts lists the top shows by country and category, so a show can be found without its name ([253c164](https://github.com/xixo/xixo/commit/253c164fa79e8df7fa8814b217fd5d7961cf407f)), refs [#122](https://github.com/xixo/xixo/issues/122)

## [0.43.0](https://github.com/xixo/xixo/compare/server-v0.42.0...server-v0.43.0) (2026-12-20)


### Features

* an email in the list and in cards shows who sent it, its subject, and when ([e0fb552](https://github.com/xixo/xixo/commit/e0fb5521af8c72b3e9184493c0a30530dd78a626)), refs [#125](https://github.com/xixo/xixo/issues/125)
* email is grouped by the day it was sent, and a card shows its sender and subject before it is read ([bd03213](https://github.com/xixo/xixo/commit/bd0321389d250870af68e5fae1b609f685fe55ec))


### Fixes

* email thread counts use an index, and an email keeps its sent date when its headers give none ([dc61fb5](https://github.com/xixo/xixo/commit/dc61fb5a7bff853abe971fcb5b565fe94af37ecb))

## [0.42.0](https://github.com/xixo/xixo/compare/server-v0.41.0...server-v0.42.0) (2026-12-20)


### Features

* **web:** the Add menu links Ask xixo to a list of past asks ([52154c0](https://github.com/xixo/xixo/commit/52154c0881e0828e5858b4260ed1fe762e2617db)), refs [#118](https://github.com/xixo/xixo/issues/118)

## [0.41.0](https://github.com/xixo/xixo/compare/server-v0.40.0...server-v0.41.0) (2026-12-20)


### Features

* Everything is the first quick button in the menu, with the xx mark ([4e95134](https://github.com/xixo/xixo/commit/4e9513465a7caebd618342d1b23608c0738efa9b))
* **ios:** outside Music and Podcasts, the player is a button on the bar ([7ebfd7c](https://github.com/xixo/xixo/commit/7ebfd7ccf903ee035010abb8a649ce92aadd6ca5)), refs [#117](https://github.com/xixo/xixo/issues/117)
* Music has artists, sorting, and a letter scroller, and the player links to the album ([60618b4](https://github.com/xixo/xixo/commit/60618b4ad29702712ad360ea4d72124b781da881))
* on a phone, the menu puts To do, Music, Podcasts, and Photos nearest the thumb ([f81bf77](https://github.com/xixo/xixo/commit/f81bf77f73701006c9e04ccc1dca9a1ac9e58046))
* the Add menu adds a resource ([aeeb4ca](https://github.com/xixo/xixo/commit/aeeb4cafd45a72f5255adb9b81e772fa7904e279))


### Fixes

* **server:** a Fastmail mailbox syncs, since the range of messages is no longer sent in quotes ([8a2926d](https://github.com/xixo/xixo/commit/8a2926dd56944e8ebecffc976b163bf38b362eda))
* **web:** menus and the search bar blur what is behind them in Chrome ([d49ce47](https://github.com/xixo/xixo/commit/d49ce479ffe5b6ff5dbb8e85b8ec440e75378821))
* **web:** the blur behind the menu shows ([5cc7eb6](https://github.com/xixo/xixo/commit/5cc7eb6087daa6100c7e7112630dfcd2ff230f30))

## [0.40.0](https://github.com/xixo/xixo/compare/server-v0.39.1...server-v0.40.0) (2026-12-20)


### Features

* **link:** a Mac opens its Claude or ChatGPT for the person who linked it ([e21c3e7](https://github.com/xixo/xixo/commit/e21c3e74864431022f05a2dc66974f5edf2db53a))
* **server:** asking opens Claude or ChatGPT on a linked Mac, and keeps each Claude session as a note ([3cfc800](https://github.com/xixo/xixo/commit/3cfc80027aa0f0c39f0f1eae3cb3d1ea29102176))
* **web:** the Ask page has Local, Claude, and ChatGPT ([3258252](https://github.com/xixo/xixo/commit/32582520823845c6b0602ee73861de1bd572f6cb))


### Fixes

* **ios:** List or Grid is in Filters and follows the web, and the menu stays put ([68740dc](https://github.com/xixo/xixo/commit/68740dc78114046c2f7c655ed100cbd2e675c140))
* **server:** removing a machine says when a folder is still busy, and archived resources stay out of use ([1710357](https://github.com/xixo/xixo/commit/17103577af2f02640256054b61a48d3fdc340eaa))
* **web:** music outside its section is a button on the bar, and a note has a title ([f213bf0](https://github.com/xixo/xixo/commit/f213bf07996b34c7f23d6b87ef603f5d9b73e802))


### Documentation

* asking with Claude or ChatGPT, and dev mode ([d59c072](https://github.com/xixo/xixo/commit/d59c072fdb1f7d3704038cc7a5f0b6bb718c7818))

## [0.39.1](https://github.com/xixo/xixo/compare/server-v0.39.0...server-v0.39.1) (2026-12-20)


### Fixes

* **web:** Filters opens with its counts sooner, and the menu blurs what is behind it ([e4f678a](https://github.com/xixo/xixo/commit/e4f678a152848a461aee2bbab3e62cd3e0441583))
* **web:** the menu, Filters, and Add are as wide as the search box ([22cc7a7](https://github.com/xixo/xixo/commit/22cc7a7aa1d3d205e729286c1432e364d77c0bcc))

## [0.39.0](https://github.com/xixo/xixo/compare/server-v0.38.0...server-v0.39.0) (2026-12-20)


### Features

* **ios:** a resource can be removed, and a second git repository added ([d25ea70](https://github.com/xixo/xixo/commit/d25ea70bee7ccb3aa29c1729cc6b1a8147ec7f9a))
* **ios:** linking a Mac offers to keep its Voice Memos ([f197da6](https://github.com/xixo/xixo/commit/f197da648399709d558cc116ab0621523492014c)), refs [#113](https://github.com/xixo/xixo/issues/113)
* **server:** a machine can open web pages, with a switch for each machine ([b19fa96](https://github.com/xixo/xixo/commit/b19fa96f9c968b3d7f7dc6b8e54054f39dab489b)), refs [#112](https://github.com/xixo/xixo/issues/112)
* **server:** a resource is removed in one step ([c6019a0](https://github.com/xixo/xixo/commit/c6019a0e6e44ad50d7ec2ca881444d9518b52e07))
* **web:** the web app looks and works like the phone app ([b8096b5](https://github.com/xixo/xixo/commit/b8096b57363134d8491d0477bdffeaec22e862f4))


### Fixes

* **server:** a prompt longer than the model's context fails at once and says what to change ([e9db24d](https://github.com/xixo/xixo/commit/e9db24d2c8746a99937838442c6353fea89627e4))
* **server:** a question that needs a web search says so when none is attached ([af2cb23](https://github.com/xixo/xixo/commit/af2cb235ee0a783d0edee189aaf548e44e486f71))
* **server:** of two resources with one key, the one that offers the command takes it ([33c1faf](https://github.com/xixo/xixo/commit/33c1fafbc08f5d8649fa8f666a549da94dc9e1ec))
* **web:** an update reaches only the subscription it was sent to ([6b51b47](https://github.com/xixo/xixo/commit/6b51b477ee12ca549a56617ae36e21c2e966508c))

## [0.38.0](https://github.com/xixo/xixo/compare/server-v0.37.0...server-v0.38.0) (2026-12-20)


### Features

* **ios:** the app links up machines, switches the built-in tools, and adds resources one question at a time ([879979a](https://github.com/xixo/xixo/commit/879979a2f09d168284ebf0aa337b8a34e0ae76ac))
* **ios:** the sign-in is tied to the phone, and its screens come from masks ([7a0a85f](https://github.com/xixo/xixo/commit/7a0a85f7794dc20f50e07fab08de2875756b6647))
* **ios:** Up next, downloads, chapters, transcripts, a sleep timer, and skipped ads ([625e01a](https://github.com/xixo/xixo/commit/625e01a3a1120245ed58b6aa7547465cbdb45f01))
* **server:** a token tied to a device works everywhere the app goes, with passes for audio and uploads ([853897d](https://github.com/xixo/xixo/commit/853897d9b67ba4d5ed13ffc7eae30800fa172f7e))
* **server:** adding a resource asks one plain question at a time, and shows what is already added ([487d8e0](https://github.com/xixo/xixo/commit/487d8e057369f86c379deea6dc2fc985c0e596eb))
* **server:** podcasts have transcripts, chapters, ad times, summaries, and a list of what plays next ([6565c8b](https://github.com/xixo/xixo/commit/6565c8b48ea7b7beadf6075eb19092b561092470))
* the logo menu opens Resources, Settings, and the account, with smaller colored tiles ([90fa5da](https://github.com/xixo/xixo/commit/90fa5dafcf13f736fb64030dd89892d8c2a56fd4))
* **web:** the web looks and works like the phone app, in light and dark ([7f158c8](https://github.com/xixo/xixo/commit/7f158c824ded16e89eb7db547f5755ff7e8ab25c))
* **web:** Up next, episode pages, skipped ads, chapters, and a sleep timer for podcasts ([354402f](https://github.com/xixo/xixo/commit/354402f833547ec26e0394a7831d1b435d123e36))


### Fixes

* **ios:** a sign-in tied to the phone keeps working at any address, through long playback, and when the app closes early ([a2388c3](https://github.com/xixo/xixo/commit/a2388c395cf963042eeacb6c9ed72e6c4ed8d1c0))
* **ios:** the first load shows that it is loading, never "Nothing in xixo yet" ([03f10b1](https://github.com/xixo/xixo/commit/03f10b1c302d56f693a91c5e8913d0741d51f203))
* **ios:** the next episode starts even when the sign-in must refresh first ([ca743d9](https://github.com/xixo/xixo/commit/ca743d93460a7db00fc2beb27e8c8488c690335c))
* **link:** the transcription part starts on a machine that never ran it ([2a83738](https://github.com/xixo/xixo/commit/2a8373890b283a4d791f22117d3c1a19aec3d2ff))
* **server:** an episode's summary ends with a whole sentence ([117aeb5](https://github.com/xixo/xixo/commit/117aeb5793f845333d269db1463c208e3c09c59a))
* **server:** each advertising break is checked line by line, so the show is never cut ([587e5ae](https://github.com/xixo/xixo/commit/587e5aef29c1542bf81136570dd9746d38e11a86))

## [0.37.0](https://github.com/xixo/xixo/compare/server-v0.36.0...server-v0.37.0) (2026-12-20)


### Features

* **ios:** the app asks for administrator access only when it is needed ([463e002](https://github.com/xixo/xixo/commit/463e00203f382d2ce1920ca150ab7f033725fbde))


### Fixes

* **ios:** Sign out, Delete, and Archive ask their question at the button ([bc587c0](https://github.com/xixo/xixo/commit/bc587c04a4749a2d42a37d64bf400fa455eec6ff))
* **link:** a Linux machine's model server starts again after the machine restarts ([1c62392](https://github.com/xixo/xixo/commit/1c62392a130b1f0fc33de2ce940016b16f1d242e))


### Performance

* **server:** machines that serve the same model share the summaries and video captions ([0d8dace](https://github.com/xixo/xixo/commit/0d8dace27799623d63232f6df9004afdf3e0b18e))

## [0.36.0](https://github.com/xixo/xixo/compare/server-v0.35.0...server-v0.36.0) (2026-12-20)


### Features

* **ios:** an administrator signs in with Face ID and stays signed in ([5bb1f0c](https://github.com/xixo/xixo/commit/5bb1f0ce76822428a4d7ef08f2c536a2f1d927ab))


### Performance

* **server:** an upload whose summary gave tags is filed at once, without the agent ([245b6ee](https://github.com/xixo/xixo/commit/245b6ee1b5414b6d1dab27efa0394665240c97b7))

## [0.35.0](https://github.com/xixo/xixo/compare/server-v0.34.0...server-v0.35.0) (2026-12-19)


### Features

* **ios:** the phone app reports its crashes and errors, and shows the Health page ([a2b5bec](https://github.com/xixo/xixo/commit/a2b5bec69d8848aaf7eb30d146658f2f3c527d1d)), refs [#91](https://github.com/xixo/xixo/issues/91) [#93](https://github.com/xixo/xixo/issues/93)
* one Health page shows whether xixo works, what went wrong, and how it does over time ([1763b92](https://github.com/xixo/xixo/commit/1763b9247fe22a5796472ec05b65fad59116ffc4)), refs [#90](https://github.com/xixo/xixo/issues/90) [#92](https://github.com/xixo/xixo/issues/92)
* **server:** the apps can report their errors, and xixo counts its own work each hour ([0f0ee65](https://github.com/xixo/xixo/commit/0f0ee659e40c663d177cd91d69c4dd7d043f299f)), refs [#88](https://github.com/xixo/xixo/issues/88) [#89](https://github.com/xixo/xixo/issues/89)


### Fixes

* **ios:** the player reaches the bottom of the screen on pages without the bottom bar ([9900a91](https://github.com/xixo/xixo/commit/9900a91ae1a8a6ae8432979763278f3210765470))

## [0.34.0](https://github.com/xixo/xixo/compare/server-v0.33.0...server-v0.34.0) (2026-12-19)


### Features

* an episode plays before it is saved, and a show opens before you follow it ([b5db2c0](https://github.com/xixo/xixo/commit/b5db2c0e9eae4fd7853bfae8bb5115572dadce31))

## [0.33.0](https://github.com/xixo/xixo/compare/server-v0.32.0...server-v0.33.0) (2026-12-19)


### Features

* the xixo logo opens every place and your account, on the web and on the phone ([9be476d](https://github.com/xixo/xixo/commit/9be476de35bcf113c4992c9f20d7dc69e3f59b82))

## [0.32.0](https://github.com/xixo/xixo/compare/server-v0.31.0...server-v0.32.0) (2026-12-19)


### Features

* To do, Music, Podcasts, and Photos open from one star button, on the web and on the phone ([8bbea1d](https://github.com/xixo/xixo/commit/8bbea1d72c64ba4df76d2de3227c260c8614630b))


### Fixes

* the home cards are all there before their counts ([f897f53](https://github.com/xixo/xixo/commit/f897f53f436bddee6ca0d968441d4835ef5b6778))

## [0.31.0](https://github.com/xixo/xixo/compare/server-v0.30.1...server-v0.31.0) (2026-12-19)


### Features

* a podcast is found by its name, on the web and on the phone ([ff97ccb](https://github.com/xixo/xixo/commit/ff97ccb500bb4cc558935c4ff021d0026174abbe))
* **ios:** quick add fits one screen and opens what each action has added ([222ec38](https://github.com/xixo/xixo/commit/222ec38ac09aa3fc6cb238ed6c829955fc6528f1))
* **ios:** the home screen has the desktop's cards, which shrink to one line on scroll ([79162b3](https://github.com/xixo/xixo/commit/79162b31f968a87bfc3d98e5d60797311d8e1adc))


### Fixes

* files that missed a summary get one, a few at a time ([b4b0399](https://github.com/xixo/xixo/commit/b4b03998fe5973a6823f22d443832c5533333a37))
* **web:** a focused field keeps its round corners and shows focus by its fill ([5e61219](https://github.com/xixo/xixo/commit/5e61219401aa3ad30bd0b8681c28d073c1208d12))

## [0.30.1](https://github.com/xixo/xixo/compare/server-v0.30.0...server-v0.30.1) (2026-12-19)


### Fixes

* **server:** premailer and Trix move to the versions that close four security advisories ([ee630a3](https://github.com/xixo/xixo/commit/ee630a3cb000cc50299688000e7de482478b658b))

## [0.30.0](https://github.com/xixo/xixo/compare/server-v0.29.0...server-v0.30.0) (2026-12-19)


### Features

* **ios:** an administrator reads xixo's problems under Account ([4f13583](https://github.com/xixo/xixo/commit/4f135831d55b09c9d8c7576fd975db6f2e4a1926))
* **ios:** the phone app follows podcasts, saves episodes, and plays them from where you stopped ([87dba31](https://github.com/xixo/xixo/commit/87dba31901131d4066b9edb4a8fefa0b4020c0a4))
* **web:** podcasts have their own pages, and the player keeps your place, skips, and changes speed ([6d8dfaf](https://github.com/xixo/xixo/commit/6d8dfaf1e92c6a020b16688ff5a194d081dac8d9))
* xixo follows podcasts, saves their new episodes to storage, and keeps each listener's place ([1dc8ed0](https://github.com/xixo/xixo/commit/1dc8ed000187d38a1dc17fbf3bee0b05138f6d5b))


### Fixes

* a podcast episode is saved whole, and your place in it is kept ([7c8395d](https://github.com/xixo/xixo/commit/7c8395d9abe4ce18329597a1d3d5e21cf8d3a613))
* bin/jobs-healthy reads the database settings again, so a healthy worker is reported as healthy ([cec3991](https://github.com/xixo/xixo/commit/cec39910edd5405b4d1bbf174eb4d4fb0ad79739))
* every episode of a long show can be reached, and the address of a show stays out of the logs ([55cf769](https://github.com/xixo/xixo/commit/55cf769e503d6ad75c62b13e4b34330ed887affd))
* **ios:** a refused request shows xixo's own reason, and a show picks up its cover and your place ([fbd4c4b](https://github.com/xixo/xixo/commit/fbd4c4bbb014f852f8b5e2e7d814906c27c3ae09))
* **ios:** a refused save or follow says so at once, and a late answer no longer replaces the list you chose ([435ca88](https://github.com/xixo/xixo/commit/435ca884d1d1b504d6c36fbb5f00658429fe45bb))
* **ios:** album covers show again ([d1f4836](https://github.com/xixo/xixo/commit/d1f4836a556cea4b423dbab55ac79e16f04e40eb))
* **web:** a show picks up its cover and your place without a reload, and the speed button fits its label ([7c83fae](https://github.com/xixo/xixo/commit/7c83faedf93a84b5b2dc6806dc37312b7502e80a))
* **web:** Music opens under the tiles, the way Photos does ([e13387c](https://github.com/xixo/xixo/commit/e13387cee12263054627ac714a2f05ff43ef5bfa))
* **web:** your place in an episode is kept when you close the tab ([e3c45a5](https://github.com/xixo/xixo/commit/e3c45a527be23ac576abe4e5048a440251cd7a91))

## [0.29.0](https://github.com/xixo/xixo/compare/server-v0.28.1...server-v0.29.0) (2026-12-19)


### Features

* administrators see a list of problems xixo found in itself ([a2f4be3](https://github.com/xixo/xixo/commit/a2f4be3be9e1dd929e108a47af9aea9db47bbcfe))

## [0.28.1](https://github.com/xixo/xixo/compare/server-v0.28.0...server-v0.28.1) (2026-12-19)


### Fixes

* an answer that holds a zero byte is kept, so one such file no longer stops all analysis ([14e2f95](https://github.com/xixo/xixo/commit/14e2f954c9fe9cfa5d02314a8233bad4ad7737ea))
* **link:** a Linux machine notices every update xixo offers it ([990a63f](https://github.com/xixo/xixo/commit/990a63f625d42ef141ac19a38afd21b57e50bbd9))

## [0.28.0](https://github.com/xixo/xixo/compare/server-v0.27.0...server-v0.28.0) (2026-12-19)


### Features

* **ios:** play music on Sonos speakers ([4a7a710](https://github.com/xixo/xixo/commit/4a7a7106476721749d6502fa2cd1c2d826f2a87f))
* **server:** every catalog starts with the same working defaults ([e37a2bb](https://github.com/xixo/xixo/commit/e37a2bb4663df71d422bdcd82a9c25d9322e6f97))
* **web:** the browser looks like the phone app, with one Filters button ([dafedea](https://github.com/xixo/xixo/commit/dafedeafc8aa4ce5618dc45e96076794b00269a9))
* **web:** To do, Music, and Photos lead the catalog, and albums play in the browser ([cd07c2e](https://github.com/xixo/xixo/commit/cd07c2ebbe8c51fa0cf9f12d4af68d436b10669e))


### Fixes

* **server:** album details are looked up when MusicBrainz is attached for one person ([09bc45a](https://github.com/xixo/xixo/commit/09bc45aec596cac3879bf29d9e6be89b574a3c6e))
* **server:** an organizer is asked about an upload once xixo has read it ([b81785b](https://github.com/xixo/xixo/commit/b81785bdfa3e502eb1ba97c4438d968739e3e852))
* **server:** an upload is stored before it is analyzed, so a model that is down cannot hold it back ([9a31c21](https://github.com/xixo/xixo/commit/9a31c2167c36023da6706c803b75f73322e61dc0))
* **web:** the Filters panel stays open between choices, and Activity rows line up again ([ae6e878](https://github.com/xixo/xixo/commit/ae6e87848d1144bd62e8d83f1f3603c3ed641212))


### Refactoring

* **web:** paging, sorting, and shared styles each live in one place ([f78a91b](https://github.com/xixo/xixo/commit/f78a91b558ee97ecc6163d9ff8db5f5f3c4b21ee))

## [0.27.0](https://github.com/xixo/xixo/compare/server-v0.26.1...server-v0.27.0) (2026-12-19)


### Features

* **ios:** music plays on a Chromecast, and To do, Music, and Photos lead the filters ([5523457](https://github.com/xixo/xixo/commit/5523457ef6950230d6d263177cfa9ec4364b1677))
* **ios:** the music player works the way Spotify's does ([78383a1](https://github.com/xixo/xixo/commit/78383a1db692386d1eb8fe94c2baeb21c6fb0108))
* **server:** a song gets a link that a Chromecast can open ([d57ea30](https://github.com/xixo/xixo/commit/d57ea3005fed6a64db68434625ba3f72fcf76b5d))


### Fixes

* **server:** links for a speaker are a read, and /cast is a reserved path ([7d1493c](https://github.com/xixo/xixo/commit/7d1493c24f3b4934ee7a0dd71cd6b689bb58e489))

## [0.26.1](https://github.com/xixo/xixo/compare/server-v0.26.0...server-v0.26.1) (2026-12-19)


### Fixes

* **ios:** a track with a cover plays without closing the app, and tapping a wide album cover opens its album ([5c775d9](https://github.com/xixo/xixo/commit/5c775d98ea943bcfb1b3535d4fc9cf192f867f24))
* **ios:** Settings opens even when the server cannot describe its build ([1b7de1e](https://github.com/xixo/xixo/commit/1b7de1ea6b2ad722bd96705235edc7f9447dd5fa))
* **server:** a file on an archived or offline machine plays from an identical copy on one that answers ([48ee129](https://github.com/xixo/xixo/commit/48ee129515cdf6a60d3b19c331bd13a08775c5b5))
* **server:** a xixo link rollout waits for a healthy server, and waits again when a build comes back ([c8c8ba9](https://github.com/xixo/xixo/commit/c8c8ba9db6361ad1f7bb0f5f482b2c023dbed600))


### Refactoring

* **link:** a signature check answers with the commit CI signed ([7862297](https://github.com/xixo/xixo/commit/78622973fe92ede93e4a0419ba6d05b3174e1d72))

## [0.26.0](https://github.com/xixo/xixo/compare/server-v0.25.1...server-v0.26.0) (2026-12-19)


### Features

* **ios:** resources can be attached, changed, scheduled, shared, and deleted, and machines approved ([0db89c4](https://github.com/xixo/xixo/commit/0db89c45699115839806063732d37fc5995c0265))
* **ios:** search works inside Music, and a long search shows Ask above the search box ([6407db6](https://github.com/xixo/xixo/commit/6407db6cf4d1e626e727cfee454d28514a2b62a0))
* **server:** tracks can be searched by words from their title, artist, or album ([c93ad74](https://github.com/xixo/xixo/commit/c93ad74ee1f144e294eba3879a5e478d0c229d4d))


### Fixes

* **server:** crass is 1.0.10, which closes two ways past the CSS sanitizer ([b9e83ab](https://github.com/xixo/xixo/commit/b9e83ab133423808687f7e674c14cad2dadc5fb4))

## [0.25.1](https://github.com/xixo/xixo/compare/server-v0.25.0...server-v0.25.1) (2026-12-18)


### Fixes

* **ios:** music stops on sign-out, resumes after a video, and reloads a track whose stream fails ([0f6753c](https://github.com/xixo/xixo/commit/0f6753c9fa4211e05c11770a1a2e707ef4834402))
* **server:** music is grouped, matched, and caught up more carefully ([84a9fee](https://github.com/xixo/xixo/commit/84a9fee5f2f3bed7b8352b517887e95c683ad677))

## [0.25.0](https://github.com/xixo/xixo/compare/server-v0.24.0...server-v0.25.0) (2026-12-18)


### Features

* **ios:** albums show the cover a music details resource found ([0bb85cd](https://github.com/xixo/xixo/commit/0bb85cdb857c34a1c36790b2c9715be7f8247589))
* **server:** a Music details resource fills in album years, track numbers, and covers from MusicBrainz ([cbb8b96](https://github.com/xixo/xixo/commit/cbb8b962d761d8efd32a5deb4da167d560c87126))
* **server:** xixo no longer updates itself, and whoever runs a server chooses when it takes a new build ([7a22300](https://github.com/xixo/xixo/commit/7a223005fd4639318658f8881424c399cfd7ff6f))

## [0.24.0](https://github.com/xixo/xixo/compare/server-v0.23.1...server-v0.24.0) (2026-12-18)


### Features

* **ios:** audio keeps playing with the screen off, with lock screen controls and a mini player ([55b017e](https://github.com/xixo/xixo/commit/55b017efb50095616ddc01dc3db025d1aaef48ae))
* **ios:** the player has a queue, and Music lists albums to play ([e9a5f5a](https://github.com/xixo/xixo/commit/e9a5f5a0eb5c386e4569843517555a27435a8bd3))
* **server:** music is filed into albums from each file's tags and folders ([940abc8](https://github.com/xixo/xixo/commit/940abc898ccd9b79cbe39e9207966f77893c457d))
* **server:** tracks with an artist and no album are listed together as Singles ([31c5b2e](https://github.com/xixo/xixo/commit/31c5b2ebf087e8b35316a77f9b3dfec677a30f65))

## [0.23.1](https://github.com/xixo/xixo/compare/server-v0.23.0...server-v0.23.1) (2026-12-16)


### Fixes

* **server:** a file streamed from a machine reaches the player ([9fa5a44](https://github.com/xixo/xixo/commit/9fa5a447da16e92b3a816b70988194e8ba4428b8))

## [0.23.0](https://github.com/xixo/xixo/compare/server-v0.22.0...server-v0.23.0) (2026-12-15)


### Features

* **ios:** home has one bar at the bottom with the account, filters, search, and add ([63c4391](https://github.com/xixo/xixo/commit/63c4391848ecfeb903fa1afc6895991b95f1e370))

## [0.22.0](https://github.com/xixo/xixo/compare/server-v0.21.0...server-v0.22.0) (2026-12-15)


### Features

* **ios:** home leaves out Ask conversations and items lose what repeats ([51b4da1](https://github.com/xixo/xixo/commit/51b4da1e253c2e13b0fc2c22a1c52ba901df8923))
* **server:** a listing can leave out Ask conversations, a file without a copy keeps its content type, and summaries describe what is in an item ([362bbc4](https://github.com/xixo/xixo/commit/362bbc414e49ae2ff2574da21e8af03b9febde60))


### Fixes

* **ios:** audio plays with the ring switch on silent and after a voice memo, and audio with no picture has a Play button ([38cdaf1](https://github.com/xixo/xixo/commit/38cdaf1bfffbf3a0cda528e4240405072bab4b48))

## [0.21.0](https://github.com/xixo/xixo/compare/server-v0.20.0...server-v0.21.0) (2026-12-15)


### Features

* **ios:** tags can be added and removed on an item, and a tag opens to everything that has it ([1eb9bc2](https://github.com/xixo/xixo/commit/1eb9bc215c871e3ca0cdb4614411f40e82ad9530))
* **server:** analysis reuses the tags already in use and files each item under five at most ([ae525f2](https://github.com/xixo/xixo/commit/ae525f2c70eb55cd4849c5c8bdd328bd7ebcca33))

## [0.20.0](https://github.com/xixo/xixo/compare/server-v0.19.1...server-v0.20.0) (2026-12-15)


### Features

* **ios:** a filter button beside the search bar holds the types and filters, and applies them to home ([5603bd1](https://github.com/xixo/xixo/commit/5603bd18087d683d6f14cd7debfca0ef213fcc60))
* **ios:** a one-row filter bar sits under the home cards, and To do opens in place ([a32d8fd](https://github.com/xixo/xixo/commit/a32d8fd303916ba87904ad88065ee0db70d4ee28))
* **ios:** filters open in a full sheet, the button shows how many are on, and home leaves tags out ([9c551f4](https://github.com/xixo/xixo/commit/9c551f4a4642002668e15b9e92a979ea12bbd1d4))
* **ios:** holding a home card stars it and moves it to the front, and the cards lose their color ([22de239](https://github.com/xixo/xixo/commit/22de239749b746ac77e8824364505a0f49e07457))
* **ios:** home search works the standard iOS way, with cards and filters as tokens in the search field ([e8aa60a](https://github.com/xixo/xixo/commit/e8aa60aa9cc83a5b6d8b9c85165909ce73b45fba))
* **ios:** open search has a glass magnifier button that shows the results, in place of the system x ([d31c03a](https://github.com/xixo/xixo/commit/d31c03a31695476b10beef154873e03a24ad9fd1))
* **ios:** search no longer remembers what was searched ([a8e3553](https://github.com/xixo/xixo/commit/a8e355308e42854af11f460ae03aed93ea83f268))
* **ios:** the home cards and filters live behind the search box, and an active search shows as a bar to change or clear ([0c1ed52](https://github.com/xixo/xixo/commit/0c1ed52da8ee285fc3e8d85c57f4cfb266267f9f))
* **ios:** the home screen drops its filter bar for a To do card, type scopes inside search, and a list or grid setting ([b68cb06](https://github.com/xixo/xixo/commit/b68cb06ba2847c53e44f2868670e020d6bcfe9f6))
* **ios:** the home screen opens with a row of small cards, one for To do and one for each kind of thing kept, each with its count ([3494d84](https://github.com/xixo/xixo/commit/3494d84060078b049052756a8c6b7bd367fa3fc3))
* **ios:** the home screen shows a card for each todo list with its open count ([bda4549](https://github.com/xixo/xixo/commit/bda454926b1ef809fbaac5151f92c7cc23366b88))
* **ios:** To do has a look of its own, a pink check circle, and the home button shows only the icon ([54632cc](https://github.com/xixo/xixo/commit/54632ccb55f99baf01f1ad80ae2472e700176962))
* **server:** the catalog lists the earliest added first when a client asks for order oldest ([8b1b9d9](https://github.com/xixo/xixo/commit/8b1b9d96857128ee9a1dcb6b60f19ed0cf29cd77))


### Fixes

* **ios:** choosing a card or filter in search goes straight to the filtered results ([0d9f428](https://github.com/xixo/xixo/commit/0d9f42877ddf2c645c47fc05581f24b87eeef3ec))
* **ios:** day titles on home scroll with the items instead of pinning over them ([f1a4102](https://github.com/xixo/xixo/commit/f1a41023bc1d948ccf96444b1113f591682187f9))
* **ios:** the filter menu has one line per item, with an icon for each type ([e6ecd9d](https://github.com/xixo/xixo/commit/e6ecd9d8fe4cc52ca039c641800dad840905089a))
* **ios:** the filter menu lists everyday kinds and keeps the rest under More kinds ([2537ca7](https://github.com/xixo/xixo/commit/2537ca7d82a69b0f94b1e3e15ee4552f1764451d))
* **ios:** To do is a cyan clipboard, since pink read as red and the check circle as a stray mark ([8a8d63f](https://github.com/xixo/xixo/commit/8a8d63f1bfd09b28837e722ee02428515db929f1))
* **link:** a model that fails to load reports the failure once, then the next ask loads it again ([c2412cb](https://github.com/xixo/xixo/commit/c2412cbe5d2dd691f0687bb28eeb19827fb6fe7f))
* **server:** a todo an agent adds keeps its source only when the run read or found that item ([878cbc0](https://github.com/xixo/xixo/commit/878cbc08e9898973b652e636fea617ec023719d5))

## [0.19.1](https://github.com/xixo/xixo/compare/server-v0.19.0...server-v0.19.1) (2026-12-15)


### Fixes

* **ios:** an Ask that runs out of time says so and offers Ask again instead of a bare "Cancelled." ([cf564aa](https://github.com/xixo/xixo/commit/cf564aa66fd0df520b5f97e577687446ff514408))
* **server:** an agent answering a question thinks only as hard as the effort on questions, and a turn spent thinking is asked again without it ([65f735f](https://github.com/xixo/xixo/commit/65f735f42cc877b280ccedab10b234ba19ff8093))
* **server:** page snapshots run on Ferrum 1.0 ([c14d371](https://github.com/xixo/xixo/commit/c14d371228edd390dc33fd657af20c4bc64d2e1d))


### Performance

* **server:** questions and analyses someone starts by hand run in a pool of their own, so bulk analysis never queues them ([c34d664](https://github.com/xixo/xixo/commit/c34d664105e779ceaaf07d1e043d9aa03478f82d))

## [0.19.0](https://github.com/xixo/xixo/compare/server-v0.18.0...server-v0.19.0) (2026-12-15)


### Features

* **ios:** a note is written on a full page with a large title, the date, a word count, and the keyboard already up ([c3d41f6](https://github.com/xixo/xixo/commit/c3d41f69054771a3eaa6c5c898e8f5b212f5037b))
* **ios:** a note's page shows what it says, and a note is labeled Note in yellow ([445420b](https://github.com/xixo/xixo/commit/445420b1b969fb6293139e3bb4f9a0f29225e392))
* **ios:** a To do screen shows every todo list, and todos are added, checked off, dated, and moved there ([b14ba18](https://github.com/xixo/xixo/commit/b14ba18de10b3db80cf52f6af9a9cfe8e1453fe4))
* **ios:** Ask opens with starter questions and a rounded composer, and the app says xixo where it said catalog ([f7a2c6f](https://github.com/xixo/xixo/commit/f7a2c6f86172b33220ec157e426377cc327f5b8e))
* **ios:** the account button shows your masks photo, or your initials when there is no photo ([caca329](https://github.com/xixo/xixo/commit/caca329d38cf5392dbbce25fbe7c313bcb708016))
* **ios:** the catalog's top bar shows the xixo mark in place of the server's name ([5b38d69](https://github.com/xixo/xixo/commit/5b38d69585c4a0da4f399f1796e3b694a2cc47ba))
* **ios:** the home field searches and asks, and Return sends a question or request straight to Ask ([0979360](https://github.com/xixo/xixo/commit/09793609a91c5cdd7c892834da4c70e8b2c23b4f))
* **ios:** the plus button opens a full-screen panel of large tiles for adding photos, voice memos, scans, files, notes, and links ([e9d0765](https://github.com/xixo/xixo/commit/e9d07656930dfe7b7f13d28989f5d7a0cb753c7b))
* **ios:** the plus panel opens Ask too, and the top bar no longer has its own Recordings button ([bc7f24c](https://github.com/xixo/xixo/commit/bc7f24ceabda35945606db0ab40868fd26a2851b))
* **ios:** the top bar holds only the plus button, and the list and grid toggle leads the filter row ([3ce1d77](https://github.com/xixo/xixo/commit/3ce1d77f36e016346593c05e9ece8f6515906a9b))
* **server:** xixo keeps todo lists, fills them from notes and voice memos, and Ask and agents change them with the todos tool ([955e9ca](https://github.com/xixo/xixo/commit/955e9ca197ad3f2611846b7b12ad146f4e3b57f0))
* **web:** a To do page shows every todo list, and todos are added, checked off, dated, and moved there ([81886e7](https://github.com/xixo/xixo/commit/81886e7d9cf9128a8ed4ee031b54cd84c5a04e60))


### Fixes

* **ios:** a machine that is away says when it was last seen, and check errors read in plain words ([256a6ad](https://github.com/xixo/xixo/commit/256a6ad5bf3ebc7aa3dca2d20a857236b0d6978b))
* **ios:** a server error reads in plain words instead of printing the page the server sent ([172a905](https://github.com/xixo/xixo/commit/172a9053dbd0e13b4ae4bed14d6c8fab2d54c00f))
* **ios:** choosing files opens a file picker that can be closed, on top of the add panel ([f0f0467](https://github.com/xixo/xixo/commit/f0f04678bdec7693c07adafc43ec61cf2e89a0aa))
* **ios:** every way to add something is named with a verb, the same in the add panel and the quick actions on the app icon ([744d3f5](https://github.com/xixo/xixo/commit/744d3f590047832737576e0c32051fda4ae44332))

## [0.18.0](https://github.com/xixo/xixo/compare/server-v0.17.0...server-v0.18.0) (2026-12-14)


### Features

* **link:** a transcription part runs whisper.cpp's server beside the models part, and a relay carries a transcription's audio as an upload ([91fd069](https://github.com/xixo/xixo/commit/91fd0691f8be48b27cdb645e6e721cc0a67fa591))
* **link:** the transcription part fetches whisper.cpp 1.9.6 built for each system xixo link runs on ([ee22d5f](https://github.com/xixo/xixo/commit/ee22d5fdf0cfd3de54d642a62a32659c0b336744))
* **server:** a machine's transcription part is attached as a Whisper model server, and audio for it is held as an upload for xixo link ([5abd91f](https://github.com/xixo/xixo/commit/5abd91f839da68f95d81686ab6254ab377a79ac0))


### Fixes

* **link:** a model pull whose stream breaks off is reported as failed instead of ready ([801c8d8](https://github.com/xixo/xixo/commit/801c8d856dfd7834530848790df43ce71bd2b074))
* xixo asks a machine again for a request its link has not begun ([535cada](https://github.com/xixo/xixo/commit/535cadac49cab3618c330c44623f0570b3a4d471))


### Documentation

* running models on a machine also runs whisper.cpp, and a transcription's audio reaches it as an upload ([b206909](https://github.com/xixo/xixo/commit/b206909c748657862a98ddf67dae1213a6b67d3a))

## [0.17.0](https://github.com/xixo/xixo/compare/server-v0.16.0...server-v0.17.0) (2026-12-14)


### Features

* **ios:** a Recordings screen lists every recording and plays it with its transcript ([28e9bd1](https://github.com/xixo/xixo/commit/28e9bd10b3bbd8ea7f4dcc5b096830843c4a5def))
* **link:** a Mac's Voice Memos recordings are read with their titles and their own transcripts ([2e9e29c](https://github.com/xixo/xixo/commit/2e9e29c91c62c0dddd8034fd5838d80570f2ad90))
* **server:** a feed's recording holds its length, its time, and its transcript, and a Voice Memos transcript is kept as it is ([9737dec](https://github.com/xixo/xixo/commit/9737dec6ac8a8e288a019a5f371a99057f3953e7))
* **web:** the link-up dialog keeps a Mac's Voice Memos with one switch ([f08efef](https://github.com/xixo/xixo/commit/f08efef76bd50158dc0134c0bc1126f9d1fe96fc))


### Fixes

* an extraction waits one minute for the machine to begin before it holds an analysis slot for the whole wait ([6b71ca0](https://github.com/xixo/xixo/commit/6b71ca07deaf98484ef952eb06ead2b0a9da608a))
* **ios:** the catalog opens items on a xixo older than 0.17, and the recording screens say so ([fc91dce](https://github.com/xixo/xixo/commit/fc91dce13b5cdad74dae963080c6ce808842ba39))
* **link:** every request xixo link takes is answered once, and an extraction says when it begins ([041cee7](https://github.com/xixo/xixo/commit/041cee735c15c2ab0fdaf01c1976e4f01d942b0e))
* the parked-analysis sweep comes back by itself while the queue is full ([f920f9d](https://github.com/xixo/xixo/commit/f920f9d6698eb6cc5cd4bf9d91112c0cf702ab63))

## [0.16.0](https://github.com/xixo/xixo/compare/server-v0.15.0...server-v0.16.0) (2026-12-14)


### Features

* **link:** a file is sent to xixo from your computer with xixo-link upload, and an upload names its place by key ([603c82d](https://github.com/xixo/xixo/commit/603c82d989471bd3e14d7da05dee386e53ce9a68))
* **link:** xixo asks the machine to share a folder writable, and xixo link rewrites its own configuration and restarts ([ef1b450](https://github.com/xixo/xixo/commit/ef1b450f3ff63d7bfc51e38b9e59c80916c597d7))
* **server:** a file lands in a folder held for a machine's operators when one of them added it, and making it a default shows it to everyone ([76135d0](https://github.com/xixo/xixo/commit/76135d0a70ae27ddaf3cf59572e655d4fc6c840c))
* **server:** an administrator shows a machine's folder to everyone through the resource tool ([1af15e7](https://github.com/xixo/xixo/commit/1af15e74c39b7e939b496881db52321ccf7dd00e))
* **server:** an administrator who operates a machine chooses which of its folders take files, from the Resources page or the resource tool ([2717c34](https://github.com/xixo/xixo/commit/2717c340b85c8dd8e968c23c722ba76e9d835bcb))

## [0.15.0](https://github.com/xixo/xixo/compare/server-v0.14.0...server-v0.15.0) (2026-12-14)


### Features

* **server:** a connector is offered the administrator scope at sign-in, so an administrator can choose defaults through tools ([75cb748](https://github.com/xixo/xixo/commit/75cb748b7a422bf48e5918cfc54f57ee591ca303))
* **server:** big files land on the machine chosen for them, and reach it without passing through the database ([7f0716d](https://github.com/xixo/xixo/commit/7f0716df50f47fb8e1b2265f49ecd96f060497e5))


### Fixes

* **ios:** signing out keeps the record of what the phone has uploaded, so signing back in does not send it all again ([d0ee57f](https://github.com/xixo/xixo/commit/d0ee57f26b141cea81fee83e9f297584f0cd7eaa))

## [0.14.0](https://github.com/xixo/xixo/compare/server-v0.13.1...server-v0.14.0) (2026-12-14)


### Features

* **ios:** phone sync is chosen by category, with switches for photos, videos, and screenshots ([0d4feb4](https://github.com/xixo/xixo/commit/0d4feb41773dcd48e5fa9d33cf1b23d050efc616))
* **ios:** resources and settings are native screens, and the account shows the person's name ([1e6bf12](https://github.com/xixo/xixo/commit/1e6bf124d1fde07df6c6622c202a33bf3fb3f987))


### Fixes

* **ios:** phone sync removes upload files it no longer needs, so the app stops filling the phone ([153fa2d](https://github.com/xixo/xixo/commit/153fa2dab955b0dd41a7d4b2cf3e0081fc2fdb3f))
* **ios:** the web page views are back, so the app builds until the native pages replace them ([61d47cc](https://github.com/xixo/xixo/commit/61d47ccafad32562fddceadb080bd01020b7dc0e))
* **ios:** the web page views stay gone, since the native screens on main no longer use them ([a023e75](https://github.com/xixo/xixo/commit/a023e7561434f71c3982e61a6a228694532a2ea0))
* **server:** a long video keeps playing and a long upload finishes, because the image no longer cuts a connection off after thirty seconds ([0383340](https://github.com/xixo/xixo/commit/038334022d7ac2225b19df9571a29a24eb73604d))

## [0.13.1](https://github.com/xixo/xixo/compare/server-v0.13.0...server-v0.13.1) (2026-12-13)


### Fixes

* **server:** a file xixo stored itself knows its size, so a video plays from the parts a player asks for ([3ea7af8](https://github.com/xixo/xixo/commit/3ea7af8e0fa9328e473ccdcf62ed976a6e923533))
* **server:** the stored byte range is read with bound values, which the security scan can see are numbers ([d3dfb5b](https://github.com/xixo/xixo/commit/d3dfb5b183f6f270c464cae6cdb2169324e77287))

## [0.13.0](https://github.com/xixo/xixo/compare/server-v0.12.0...server-v0.13.0) (2026-12-13)


### Features

* **ios:** content types read as plain names with matching icons, and an asked note opens as its conversation ([378331f](https://github.com/xixo/xixo/commit/378331f57b342242a6e620d5ba6b5b496acdfbcd))
* **ios:** the catalog narrows to photos, videos, and the other kinds of file, alone or together ([efa8e27](https://github.com/xixo/xixo/commit/efa8e27f1d331ef70197b6f4259781125a40e458))
* **server:** a slice names several kinds of file at once ([9c48b35](https://github.com/xixo/xixo/commit/9c48b35a8b75274d2cf44fec3761b092d087691c))


### Fixes

* **ios:** each navigation stack declares its destinations once, so the back button and rows keep working after an Ask thread opens ([67999a4](https://github.com/xixo/xixo/commit/67999a4def7fd192c7e67866cc67e0a16464b618))
* **server:** a model server's refusal reads as the reason it gave, not its raw body ([f3d88fa](https://github.com/xixo/xixo/commit/f3d88fa1178ca30ed2ec99dcc32b6d2b45a3c28e))


### Performance

* **server:** slice counts are tallied one part at a time, and unanalyzed files are found by an anti-join ([437550c](https://github.com/xixo/xixo/commit/437550c386e7264ba6403d77a8ef66c1034734d2))

## [0.12.0](https://github.com/xixo/xixo/compare/server-v0.11.0...server-v0.12.0) (2026-12-13)


### Features

* **ios:** a search shows Searching while it runs and dims the results it is about to replace ([53dfae0](https://github.com/xixo/xixo/commit/53dfae02e7b1092aa0e5e56fe8b28a6649e58620))
* **ios:** an upload that is not stored yet plays and opens from where xixo holds it, says so on its page, and a video that cannot play says why ([a9a8ce5](https://github.com/xixo/xixo/commit/a9a8ce5f06e96bfce5a8f1fe811ca7c67804fdd5))
* **server:** an upload that is not stored yet is served from where it is held, in the byte ranges a player asks for ([0aafd7c](https://github.com/xixo/xixo/commit/0aafd7c3a87b8ac6365d2990c3bbdd0543f2a113))


### Fixes

* **ios:** the player's corner close button shows only while it is still loading ([376d9d9](https://github.com/xixo/xixo/commit/376d9d930ad157d6119cef94692417e8a9d836bf))
* **updater:** the registry's tag listing is read page by page, so a release past the first two hundred tags is found and applied ([8737e1d](https://github.com/xixo/xixo/commit/8737e1d798c38e65d349a93f5d5cdc26ec8eafaa))

## [0.11.0](https://github.com/xixo/xixo/compare/server-v0.10.0...server-v0.11.0) (2026-12-13)


### Features

* **ios:** a video or recording plays as it streams, an item lists what is connected to it, and the filters count in thousands ([4f00dbe](https://github.com/xixo/xixo/commit/4f00dbe36f718b61314582b388c2f4611bf26f9b))
* **ios:** an image opens full screen at full resolution with pinch to zoom, the item page keeps its actions in the toolbar and its details folded, and a loading player can be closed ([71327ff](https://github.com/xixo/xixo/commit/71327ffafd4dbc3f6e6791cf58c580b2f6b97f69))
* **ios:** the catalog is an edge-to-edge photo grid by day, and an item opens on its picture with actions under it ([2ddf8de](https://github.com/xixo/xixo/commit/2ddf8de8af951efab0c5dd72ca1216ea6ef37f98))
* **ios:** the connect screen takes a xixo id, a bare username on xixo.network or a server with an optional username, and the username prefills the masks sign-in ([e7e8452](https://github.com/xixo/xixo/commit/e7e8452414d9a621884ae243b06a9cb66e973b6c))
* **ios:** the sign-in screen is the web's gate, on brand with the mark, the cycling line, and Yours to make ([7dfb4bd](https://github.com/xixo/xixo/commit/7dfb4bd918208d312a12537fb0dd4917babdb4e4))
* **ios:** the tab bar is gone, Ask opens as a sheet from the catalog, and the app traces what an item opens and how long a video takes to start ([b290927](https://github.com/xixo/xixo/commit/b2909272629e3d1c7d82b7c00d707fd07d74b1e9))
* **ios:** xixo can lock behind Face ID, and hides its screen in the app switcher ([8485e9b](https://github.com/xixo/xixo/commit/8485e9b4dbe5ae24fddefbb570d5d169b932a070))
* **server:** a file streams from its machine as the bytes arrive, in the byte ranges a player asks for ([2102518](https://github.com/xixo/xixo/commit/21025182e82f539f5c738f707e462ebba063ad59))
* **web:** the gate reads xixo.network, then Yours to make… in bold Helvetica with the word slid in, coloured by its kind ([74d954c](https://github.com/xixo/xixo/commit/74d954c657159862b6e6849fc78efe3a9d52c9bc))


### Fixes

* **ios:** a request cut off by leaving the screen no longer shows as a failure, a page that fails to load offers to load again under the list, and coming back to the catalog keeps the pages it had ([865575e](https://github.com/xixo/xixo/commit/865575ee46517a13d302890e50a197c329a0a0f1))
* **ios:** an item's title sits at a readable size, its actions read in white, and the bar drops the repeated type ([00d53f5](https://github.com/xixo/xixo/commit/00d53f5f6bb6c6ba2975aa82a5040a93cddfc087))
* **ios:** CI builds the app on the macos-26 runner, whose Xcode 26.6 has the iOS 26 SDK ([8df57a3](https://github.com/xixo/xixo/commit/8df57a370e78ca3af5963bb4fe8428f02f814c80))
* **ios:** photo sync sends uploads itself while xixo is open, six at a time ([1a731fa](https://github.com/xixo/xixo/commit/1a731fa4dcd024187def9aa05b7ae3dcd8ad0145))
* **ios:** the catalog loads its next page whenever the spinner is on screen, so a page that was skipped while another load ran no longer leaves the list stuck, and the app keeps a trace of sign-in and loading ([79882ba](https://github.com/xixo/xixo/commit/79882ba6bbd6e9395448da6ae987a769f37df5e9))
* **ios:** the word keeps changing with Reduce Motion on, by a fade instead of a slide, on the phone, the web gate, and the docs, and the field asks for a xixo address ([1367324](https://github.com/xixo/xixo/commit/136732416542b67bd99399520b71d7ffe39b745e))
* **ios:** the word slides in through an explicit animation on the stack, and take replaces buy on every splash ([4eb3330](https://github.com/xixo/xixo/commit/4eb3330e6c02f86929ea7952356b642a3eef8da9))
* **link:** the link builds with go1.26.12, x/net 0.64, and go-jose 4.1.9 ([30cd6d2](https://github.com/xixo/xixo/commit/30cd6d2ebc1b47909cb85b004f77440cb3b9b404))
* **server:** the built-in masks comes from the masks-client 0.17 and masks 0.20 gems ([ffa7614](https://github.com/xixo/xixo/commit/ffa7614f1572862416e0f514a931e2ffc3544bce))


### Documentation

* the homepage is the splash, xixo.network and Yours to make…, with the overview below it ([ee0981f](https://github.com/xixo/xixo/commit/ee0981f7ef1f0420fe346ab70976d3038b049812))
* the homepage is xixo blue edge to edge, Yours to stays still while the word changes, and signing in lives on the security page ([099abe5](https://github.com/xixo/xixo/commit/099abe5916e22475b550ddfbc900459df3a5b8f1))

## [0.10.0](https://github.com/xixo/xixo/compare/server-v0.9.0...server-v0.10.0) (2026-12-08)


### Features

* **ios:** items appear in Spotlight, and an item's note and title change from its page ([a18ef9c](https://github.com/xixo/xixo/commit/a18ef9c975a419536c82c26514bd3f83959e0921))
* **ios:** pages the app opens in its browser view are signed in as you ([233d3a5](https://github.com/xixo/xixo/commit/233d3a5844c25be9c07cde0ac3433221cf84c945))
* **ios:** phone sync can upload over cellular data when you turn it on ([7eadd4f](https://github.com/xixo/xixo/commit/7eadd4f5526bd91f2c1fd2898274b05380c60328))
* **ios:** phone sync shows as a card with a progress ring, what it waits for, and one action ([20ffc63](https://github.com/xixo/xixo/commit/20ffc63b9f8cdb19bb4d91b757b2c60d0b6c1091))
* **ios:** pressing an item in the catalog offers Ask about this, Share link, and Copy link ([39698f8](https://github.com/xixo/xixo/commit/39698f897a9ca4c576fdecf7036d871ff07134bb))
* **ios:** the app icon offers Ask, Scan, Note, and Link, and the catalog opens from the last page it saw ([5277837](https://github.com/xixo/xixo/commit/527783761d928b711604841a2b9b5e22457f9aaa))
* **ios:** the app opens xixo's settings and resources in a browser view ([af383e1](https://github.com/xixo/xixo/commit/af383e10c3a92eb71f6597520dd1b8ac0e66c47f))
* **ios:** the Ask tab keeps the questions this phone asked and reopens each thread ([04bb6db](https://github.com/xixo/xixo/commit/04bb6dbd09fea7299a875943bcd538e83c0f47a0))
* **ios:** the catalog shows as a grid of pictures, and pictures stay on the phone between launches ([2fad6c8](https://github.com/xixo/xixo/commit/2fad6c8829a8e28f492a7fa144d705114099aad6))
* **ios:** the phone scans documents, filters the catalog by type, and answers Siri and Shortcuts ([0d0dd75](https://github.com/xixo/xixo/commit/0d0dd75c3d87955ea7d6ec5570eb0cdd55ee8dac))
* **ios:** the phone syncs its photos, videos, and voice memos to a folder you pick ([bca89a3](https://github.com/xixo/xixo/commit/bca89a3b944451f47b2b69f4fdb50c1cf2147c60))
* **ios:** the phone takes a photo straight into xixo, remembers recent searches, and hands a search to Ask ([f9695ba](https://github.com/xixo/xixo/commit/f9695ba9955c94caa0e226360152075fe9407ed6))
* **ios:** widgets, Control Center buttons, and xixo:// links open Ask, Scan, Note, and Photos ([a384aa9](https://github.com/xixo/xixo/commit/a384aa913089790f250a3422571c6e5cd1b3c301))
* **server:** an upload can name the resource it is stored in ([5f01192](https://github.com/xixo/xixo/commit/5f01192b91d97d82a4f487d95ad66022ba995341))
* **server:** pages the iPhone app opens arrive signed in, on masks 0.15 and masks-server 0.18 ([8ebbe3d](https://github.com/xixo/xixo/commit/8ebbe3d761704953ca11524fb61776b66e3ffa84))


### Fixes

* **deps:** websocket-driver 0.9.2 closes two memory exhaustion advisories ([431c669](https://github.com/xixo/xixo/commit/431c66924ae345ed29728252a4217002b7aaff47))
* **ios:** an item's edits compile under the Swift on the CI runner ([aa6837f](https://github.com/xixo/xixo/commit/aa6837fe0f0cac86d4d08186a64c051b04462397))
* **ios:** phone sync stops on a run of failed photos, says it waits for Wi-Fi, and never gives up on a photo because of an outage ([1e50482](https://github.com/xixo/xixo/commit/1e50482c3726200bd6b399f37231f7cc059bedb2))
* **ios:** photo backup exports a photo off the main actor by its identifier ([d47bd6b](https://github.com/xixo/xixo/commit/d47bd6b18935016d6e2025e3d69c90c859eb0aeb))
* **ios:** Resources, Settings, and Open xixo open from the account menu ([835bb79](https://github.com/xixo/xixo/commit/835bb7961650f0f2793f6d60a6f51aedbcc02939))
* **ios:** sign-in verifies the ID token masks issues against its published keys ([501ad47](https://github.com/xixo/xixo/commit/501ad4778d94d1dbe75f4937ad74ebf26955c1da))
* **ios:** the share result text is built in steps the CI compiler can type-check ([11052ae](https://github.com/xixo/xixo/commit/11052ae5261e523450cf9c0215ea4e2195216c15))
* **ios:** the share sheet reads a shared file's name before loading it, so it compiles under CI's Swift ([2e19467](https://github.com/xixo/xixo/commit/2e194675c17ae5739fd56d0a71baf7f42a5655f8))
* **server:** an item without a thumbnail shows its preview in the catalog ([c8d2266](https://github.com/xixo/xixo/commit/c8d2266917868e3d2e05d86ed4f7806e2ee807fd))
* **web:** the channel switcher on the server card is wide enough for its words ([4e3c87e](https://github.com/xixo/xixo/commit/4e3c87ec2d724c68f2d8c06beb84c359fc38ffec))


### Performance

* **server:** an uploaded picture has a thumbnail within seconds instead of after analysis ([41ef82f](https://github.com/xixo/xixo/commit/41ef82f7257bff32660772b39d6be477eb57f167))

## [0.9.0](https://github.com/xixo/xixo/compare/server-v0.8.0...server-v0.9.0) (2026-12-07)


### Features

* **ios:** the phone shares into xixo, asks the catalog, adds photos and files, backs up new photos, and organizes what it adds ([d23d391](https://github.com/xixo/xixo/commit/d23d391fa15e9a880fd7a1d59bac7f00325d789f))


### Fixes

* **ios:** a cancelled load of the phone settings is not shown as a failure ([a0218e2](https://github.com/xixo/xixo/commit/a0218e2645f7e61ef903daa97bbc649e3032e4ad))
* **ios:** sharing works against a xixo that still redirects after a share ([22b56f2](https://github.com/xixo/xixo/commit/22b56f2f7c717602bd3933b60f028f980ee145ee))
* **ios:** the ask field sends on return and lets the keyboard go ([ff824b4](https://github.com/xixo/xixo/commit/ff824b4958d2fc3f4046b12695157fe685441c76))

## [0.8.0](https://github.com/xixo/xixo/compare/server-v0.7.0...server-v0.8.0) (2026-12-07)


### Features

* an organizer copies files out of a read-only folder and leaves the originals where they are ([8dc1460](https://github.com/xixo/xixo/commit/8dc146073c584c794657f95d5994da41efb47ba2))

## [0.7.0](https://github.com/xixo/xixo/compare/server-v0.6.1...server-v0.7.0) (2026-12-07)


### Features

* a git repository xixo hosts can live on a machine that runs xixo link, which keeps it in its own folder and serves each push and clone through git http-backend ([a4702d1](https://github.com/xixo/xixo/commit/a4702d189234ab5e4999506c38a4f54f8ad6f223))
* an organizer keeps any writable folder in order by a prompt you write, and Resources lists each one under Organizers ([db66b44](https://github.com/xixo/xixo/commit/db66b44f60d5031961a691e30d4f2dc4d621a107))
* **catalog:** a filtered list is saved as a view, and Export and Move take the filters ([0bd522b](https://github.com/xixo/xixo/commit/0bd522b88e0ec40a307fff3c33e66d086c775b19))
* **ios:** an iPhone app signs in through masks and searches the catalog ([42cf6b9](https://github.com/xixo/xixo/commit/42cf6b9431099a6e0a2fa5a3e55f9485e98c3681))
* **link:** a chat on a model Ollama has unloaded says it is loading instead of timing out ([e71bb48](https://github.com/xixo/xixo/commit/e71bb4820d1529ca23d38ae89ae8ec9348e619f9))
* **link:** xixo-link git-credential hands git the token from xixo-link login, refreshed when it is ending ([0d6a4fd](https://github.com/xixo/xixo/commit/0d6a4fd211ea3cf1eb829a2b1d8ce5032232e504))
* **server:** a machine gives xixo a space, a charter proposes what moves into it, and a person approves from a queue ([1c1ec8f](https://github.com/xixo/xixo/commit/1c1ec8fd7d93cbf699b058ee611044053662d085))
* **server:** a machine keeps files once it is online nine days in ten, reads once it passes a test file, and its carried bytes are counted ([259baad](https://github.com/xixo/xixo/commit/259baad141f7c3ad322d600ce38db9cae246cef5))
* **server:** a move into a space goes back to where the file came from for 30 days ([42a71b5](https://github.com/xixo/xixo/commit/42a71b595357e6a69752b21ddedebef76f2e1cd8))
* **server:** a space has a layout that places moves by the file's own date, and a twin is offered for removal instead of a move ([072f1c7](https://github.com/xixo/xixo/commit/072f1c7da7dfbf3f1640e9a1a35d179a81752f15))
* **server:** a space is chosen on its folder's row, a host is a machine that keeps files, and a charter may organize on its own within caps ([236a9d9](https://github.com/xixo/xixo/commit/236a9d917fabd6a192e20105c7cc6ad8c9c21dcf))
* **server:** Activity opens with how the catalog was used over the past 7 or 30 days ([eac62f3](https://github.com/xixo/xixo/commit/eac62f36839a4c4ed3afe270ff2b5c81e782ba16))
* **server:** five minutes after xixo starts on a new build it checks that build for real, and Hub's card lists what passed and what failed ([3a38d4d](https://github.com/xixo/xixo/commit/3a38d4dfe092b52dd092c4a9903894501912c2d2))
* **server:** new files are organized as they arrive, and a space learns which folders it draws from ([4d0d718](https://github.com/xixo/xixo/commit/4d0d7182ea30a61c00171610f8f6060deceb03b4))
* **server:** Settings &gt; Updates says when CI has signed a newer xixo-updater than the one running ([2431449](https://github.com/xixo/xixo/commit/2431449ec022f81e6219a931b286ec29f8a24d41))
* **server:** xixo hosts git repositories that people push to and clone from over HTTPS ([b8e7b37](https://github.com/xixo/xixo/commit/b8e7b378014f9d12d899bec1d37520a2551aa767))
* **web:** a machine's updates live on its card, and the Updates page is gone ([725ff0c](https://github.com/xixo/xixo/commit/725ff0c6b16ee05c0798800493b6859bba19f11c))
* **web:** each machine is a compact card on Resources, and opening one shows its plan, folders, and models ([6e12219](https://github.com/xixo/xixo/commit/6e12219036f44ddc8af51c6567600cc25770b882))
* **web:** the server's card lists the repositories it hosts, each with its clone address and a Copy button ([9523278](https://github.com/xixo/xixo/commit/9523278a2e9a986725d821cd1c2b2b4831fbcbcc))


### Fixes

* **link:** the gate removes the builds it no longer keeps ([5b37420](https://github.com/xixo/xixo/commit/5b374201fb5cade16dd0c592c0e5800b92daf196))
* **link:** the models part cannot see folders under /srv, /mnt, /media, /opt, or /var/lib, and the link container drops two settings nothing read ([803d830](https://github.com/xixo/xixo/commit/803d8308ffc944a0dda32fa62a5c7874ad00c173))
* **link:** the update service can write xixo link's folder on a machine that switched from the old updater ([69cccb9](https://github.com/xixo/xixo/commit/69cccb925e06d8b5888d23008eff6d24c9edc72d))
* **link:** the updater notes a registry that does not answer as a failed check, and a live stack watches it ([70b127a](https://github.com/xixo/xixo/commit/70b127afeb10e99b1fa3df015b46519809a5c25f))
* **link:** xixo link builds with go1.26.11, which closes the net/http advisory govulncheck stops CI on ([d2437ba](https://github.com/xixo/xixo/commit/d2437ba7cad3e2f58ff94aee7a18afd5a5136f53))
* **link:** xixo-link add installs, enrolls, and starts a machine in one ssh session, so sudo asks once and the status keeps its lines ([0801c60](https://github.com/xixo/xixo/commit/0801c60b7df7864ea3cd9fe034c47324f3a35739)), closes [#39](https://github.com/xixo/xixo/issues/39)
* **server:** a catalog sync that moves xixo's own refs during a refused push no longer makes Activity list that push as pushed ([a5888d2](https://github.com/xixo/xixo/commit/a5888d2cb110c5ad469ee521bc598f3349cbfef5))
* **server:** a failed update stops showing on the machine card once a later update arrives ([ec24e27](https://github.com/xixo/xixo/commit/ec24e27b02e84e38c70b9056abf54e615be342d1))
* **server:** a file waiting on a model server that is gone is summarized once another answers, and files never summarized are tried every hour ([c669dcc](https://github.com/xixo/xixo/commit/c669dcc58522c0e97751183e31f3417a32e5de0a))
* **server:** a push git refused in full shows in Activity as refused, and a push that changed nothing is no longer listed as pushed ([15253ba](https://github.com/xixo/xixo/commit/15253ba3c68e766312aad17c6210a2ba5ce5b6e8))
* **server:** a repository deleted while its machine is away is removed when the machine next connects, and Activity lists each removal ([31d7820](https://github.com/xixo/xixo/commit/31d7820ad7bd06e4723bae5b13cd6c611f8f8693))
* **server:** a settled proposal stays readable, only an administrator writes or runs a charter, and a file on the space's own machine is never proposed ([fb92774](https://github.com/xixo/xixo/commit/fb927742e91b18b8167279830e3c887dc5b3549f))
* **server:** failed analyses go back to wait for the model server in the order of their files ([fdf4c6f](https://github.com/xixo/xixo/commit/fdf4c6f0cd9fad748947f14b712bd29dab00d10e))
* **server:** masks' maintenance schedule and root discovery come from masks-server 0.16 ([b552cc5](https://github.com/xixo/xixo/commit/b552cc5b3fbe684b77a77ecdcae0ab1f9dbc3009))
* **server:** Ruby 3.4.13 closes the remote code execution advisory Brakeman stops CI on ([fe18cd7](https://github.com/xixo/xixo/commit/fe18cd7936b05fb31510681499d18c992739574e))
* **server:** the after-update check asks the model server analysis uses, so a tenant with no server marked as the default no longer fails it ([a895fab](https://github.com/xixo/xixo/commit/a895fab9e138ae2015e42212e6a91d939472aa8c))
* **server:** the Brakeman ignore file is back, since CI still reports the download action's send_file ([fdcc943](https://github.com/xixo/xixo/commit/fdcc9430de4f2db89ae5e3259e487eb4f8cc3601))
* **server:** the cable listener ends quietly when it is stopped while waiting to listen again ([7c4a12d](https://github.com/xixo/xixo/commit/7c4a12d590ececc5ee972d0aa14ef1d59d0987f2))
* **server:** the command-line sign-in asks masks for offline access, so xixo link gets a refresh token and git keeps signing in past the first hour ([8bf61f3](https://github.com/xixo/xixo/commit/8bf61f3ee058ce71a387f453292c6bf03e12ccc9))
* **server:** webauthn moves to 3.5.2, past the substring origin match in GHSA-97v8-p42x-qfhv ([88e589f](https://github.com/xixo/xixo/commit/88e589fb696d26d5750dcc3d9b03cca0e7317417))
* **server:** xixo keeps pruning its own queue when masks is embedded ([044eddd](https://github.com/xixo/xixo/commit/044eddd1905da156dab0d2386d5144e81dc25df3))
* **server:** xixo keeps the output git sends back from a machine, so a push or clone of a repository there finishes, and the repository's check asks the machine to make it ([98baf3c](https://github.com/xixo/xixo/commit/98baf3cc1d227e3a0abd2723387988a23912346b))
* **web:** a machine whose xixo link runs git shows Add to on its card, so a repository can be made there when it runs no model server xixo found ([4c3f771](https://github.com/xixo/xixo/commit/4c3f771ac3ff622e931278d4871dfe5926b88738))


### Performance

* **server:** the digest pass fingerprints files until its budget is spent instead of 20 a minute ([7c6bc83](https://github.com/xixo/xixo/commit/7c6bc8333212ede85415509840d17af81caff01f))
* **server:** the digest pass runs on the sync queue, beside the syncs that find the files it hashes ([9768853](https://github.com/xixo/xixo/commit/9768853b1eec001c64cc2c5a980c5603f5027b22))
* **server:** the summary schema caps its entity and tag lists, so a summary stops instead of spending its whole token budget ([50f31f0](https://github.com/xixo/xixo/commit/50f31f0e9e00c01e7708a74ebf2994a38d6569b5))


### Documentation

* every guide, concept page, and README matches what xixo does now ([44d034b](https://github.com/xixo/xixo/commit/44d034bc7859bfcc8280ec62678261fc374db21b))
* every hand-written page leads with the command, config, or steps, and keeps each limit, default, and error in a table ([64b4207](https://github.com/xixo/xixo/commit/64b4207a41ee4d4f42c69c6d7c62b5ca7598f24b))
* **link:** the live updater stack's README says where each run's findings go ([dd4a00a](https://github.com/xixo/xixo/commit/dd4a00a61656fb4bb682137f8536163e59ea0c1f))
* **server:** a guide says how to make a repository in xixo, let git sign in, push, and clone ([fd0d17f](https://github.com/xixo/xixo/commit/fd0d17f04153856a978e41b59ae1bfaf02694d8a))
* the after-update check asks the model server analysis uses ([8391b7f](https://github.com/xixo/xixo/commit/8391b7f298ab65c7ee5f73dcffca0ec923d35b99))
* the macOS sandbox covers each extraction program, and the models part's hidden folders are named ([43f93ec](https://github.com/xixo/xixo/commit/43f93ec02bc4d8bc8c377cbc1f0a9edf492186d9))
* **web:** the guides say what a machine's card shows and what opening it shows ([2468ee2](https://github.com/xixo/xixo/commit/2468ee2e9ad7058e8a0b603ae5d0bbb412d9efc0))

## [0.6.1](https://github.com/xixo/xixo/compare/server-v0.6.0...server-v0.6.1) (2026-11-07)


### Fixes

* **server:** rails 8.1.4.1 closes the Action Pack, Active Storage, Action View, and Active Support advisories bundler-audit stops CI on ([9cd15c8](https://github.com/xixo/xixo/commit/9cd15c8bc15dd64319a76a63feb10a9ada40ef16))
* **server:** rails-html-sanitizer 1.7.2 closes an XSS advisory about shared scrubber state ([0308876](https://github.com/xixo/xixo/commit/0308876b0861f65f6f7aec1a877e52f0518ecd66))
* **server:** the lockfile names masks 0.13.0, the release that carries the error names xixo already uses ([f6fc80a](https://github.com/xixo/xixo/commit/f6fc80a10797420216bd5dfa482a0ee56bbcf227))
* **server:** xixo names the masks client's errors Refused, InvalidToken, Forbidden, and Unavailable, as the masks gem does from its next release ([3ce1b80](https://github.com/xixo/xixo/commit/3ce1b802614caf0ab5225decb11b0a6baa97c2b2))
* **updater:** the gate leaves a container alone when it already runs the current build ([e564184](https://github.com/xixo/xixo/commit/e564184d65255a441d0bc33a729be1cfd794443b))

## [0.6.0](https://github.com/xixo/xixo/compare/server-v0.5.0...server-v0.6.0) (2026-11-01)


### Features

* **server:** CI rehearses a rollback of every build, and the Updates page says what a rollback does to the database ([eb7c371](https://github.com/xixo/xixo/commit/eb7c371b38a000b5b5204b26fe88d9242b4698b2))

## [0.5.0](https://github.com/xixo/xixo/compare/server-v0.4.0...server-v0.5.0) (2026-11-01)


### Features

* **link:** a release carries the launch agent and a supervisor epoch, so a Mac takes a changed plist or supervisor through a helper that reloads the agent ([7da2111](https://github.com/xixo/xixo/commit/7da2111e4af348f64f3483dca4b8c1fea9ae0267))
* **server:** a release of xixo link rolls out in steps, and Settings &gt; Updates steers each machine ([e38233a](https://github.com/xixo/xixo/commit/e38233af8191db0d5d29af6b6057359adabf7100))


### Fixes

* **server:** graphql and addressable move past their security advisories ([b906edd](https://github.com/xixo/xixo/commit/b906eddca76a6a5fedd1deb04f48c2ba1dc35095))
* **web:** the Updates page compiles when only one of its two queries fails ([7650d64](https://github.com/xixo/xixo/commit/7650d64e290dde03c16d5ab85a732d641cb6b0c7))


### Documentation

* **guides:** a release reaches a Mac's launch agent too ([e3d448c](https://github.com/xixo/xixo/commit/e3d448ca9be27b1663bd444fba989d69864fcb38))
* **guides:** the update paragraph wraps at the column the page uses ([a0f91d5](https://github.com/xixo/xixo/commit/a0f91d5d91952101f501a6979c8acb75f8d82b60))

## [0.4.0](https://github.com/xixo/xixo/compare/server-v0.3.0...server-v0.4.0) (2026-10-31)


### Features

* **server:** the machine xixo runs on is called Hub ([15e263c](https://github.com/xixo/xixo/commit/15e263ca226661d22b57e2ae1d5803ad9c1fe836))
* **web:** the catalog header is one scrolling row on a phone, with the views, the count, the type, the view switch, and the filters side by side ([e9d54a3](https://github.com/xixo/xixo/commit/e9d54a3ec384c84c77b14fe7013aca81f2d91659))


### Fixes

* **link:** xixo link on macOS exits with a status that brings it back when it is told to stop, and the supervisor logs why it stops ([83b12b8](https://github.com/xixo/xixo/commit/83b12b8a9ae19a124eea11f7402cfaddbd1324d1))
* **server:** a file kept in default storage counts and filters by its kind, the way a file with an original on a machine does ([d4b248a](https://github.com/xixo/xixo/commit/d4b248a06de199f0b9757fc1cfab4b26ed5d1c29))
* **server:** a machine that comes back has its offline folders and model servers checked at once, so they stop showing offline without a recheck by hand ([b1133e1](https://github.com/xixo/xixo/commit/b1133e1092cb51ea72e767393a6896c5795379ce))

## [0.3.0](https://github.com/xixo/xixo/compare/server-v0.2.0...server-v0.3.0) (2026-10-31)


### Features

* **catalog:** the catalog filters by machine, folder, analysis state, kind, and date, and keeps the filters in the URL ([df6304e](https://github.com/xixo/xixo/commit/df6304ec3e3984752c2054573e0e1980c8b7d48d))
* **link:** a long recording is heard in ten-minute parts spread across it, so a film's transcript covers the whole film and no part is too long to transcribe ([80e5010](https://github.com/xixo/xixo/commit/80e5010a5982e10c1b963ef95d6ff221dd7e555a))
* **link:** a machine installs only a xixo link that CI signed, and never an older release than it has run ([59ff790](https://github.com/xixo/xixo/commit/59ff7908ce7dbcc677c2f31f482c71d82e1527d4))
* **link:** a parts package fetches a part's build, unpacks it, runs it, checks its health, and rolls back ([a8b1802](https://github.com/xixo/xixo/commit/a8b1802860154235cb89cb3ad7afa0b3e823b781))
* **link:** a relayed write fetches its upload part by part while xixo is still receiving it ([3bd0ac5](https://github.com/xixo/xixo/commit/3bd0ac5ecef3e6eaa77357388e330619c3cbdbe9))
* **link:** a signed release carries the units and the apt packages, and a root update service installs it on every Linux machine with no rerun ([b34499f](https://github.com/xixo/xixo/commit/b34499f394a95df69b2e8892f7fc95e5202743d5))
* **link:** each file xixo link lists or writes names its device and inode, so xixo can tell a renamed file from a new one ([ad872a6](https://github.com/xixo/xixo/commit/ad872a616ce9a7f5fdbec9cac0841bf994e1438d))
* **link:** install makes the xixo-link-part account that the part units run as ([b86456d](https://github.com/xixo/xixo/commit/b86456d9cbaff21b21080e448c187ea40ca04802))
* **link:** linking up names the machine the way xixo shows it, links to its card, and says plainly what to do while it waits for approval ([34e95d8](https://github.com/xixo/xixo/commit/34e95d824318ef04adadd2d2dead12b08ef4b769))
* **link:** the link-up command numbers its steps, says why sudo asks for a password, keeps apt's output in a log, and ends with a summary of the machine ([c7e5ddf](https://github.com/xixo/xixo/commit/c7e5ddf7ac78d3dd81f28670c3d328d0dd911404))
* **link:** xixo link describes the machine, with its GPUs, battery, and readers, and the configuration keeps only folders, lend, and parts ([d9da24e](https://github.com/xixo/xixo/commit/d9da24ee650e1fdd5fe76873fe426f57d952db88))
* **link:** xixo link installs itself, signs a person in, and links a machine over ssh ([9c5b784](https://github.com/xixo/xixo/commit/9c5b784243d2dae04fe77a77b8b77f81ebbe4924))
* **link:** xixo link reads a part of a file by offset and length, and streams a write straight into the shared folder ([408d6f3](https://github.com/xixo/xixo/commit/408d6f38dd23aabe5e3e10d3ddd40d45907e03e2))
* **link:** xixo link removes a file only when its bytes match a SHA-256 xixo names, and a write keeps the modification time it is given ([4c8112a](https://github.com/xixo/xixo/commit/4c8112a7ee8f453c1f8e65de0eeefa5947d34c7d))
* **link:** xixo link takes a version that names its commit after the release it follows ([ed75654](https://github.com/xixo/xixo/commit/ed75654900bc3d49e9b63ad3a07350198f176fd8))
* **link:** xixo link updates itself to the build xixo names, checks its SHA-256, and goes back when the new one does not connect ([bd223c6](https://github.com/xixo/xixo/commit/bd223c6cf39e92cf9615f36bb8da8e60a8870a4c))
* **link:** xixo-link status shows the machine's name, its card in xixo, its folders, and how to check on it, and xixo-link alone lists what it can do ([e0c4a1f](https://github.com/xixo/xixo/commit/e0c4a1f8ea3fe6b3b5ff984a8333d9aa8af63c6d))
* **server:** a folder synced once follows every change xixo link sees, with or without a schedule ([20dea23](https://github.com/xixo/xixo/commit/20dea23f25cfc901ffd9d862012ef55ddfe14a3f))
* **server:** a machine describes itself when it links up, xixo plans what it does, and one approval with switches replaces the settings message ([26924e1](https://github.com/xixo/xixo/commit/26924e1d09b81414a4bce500a0fa335b3d64be23))
* **server:** a machine with a usable GPU runs the models part, and xixo attaches the Ollama it brings up ([4aee3d2](https://github.com/xixo/xixo/commit/4aee3d223025b0528f7afd41730cb4cba1fb5b8a))
* **server:** a model backend learns which of its models read images, picks one for the vision role, and never sends an image to a model that cannot read it ([5d75a51](https://github.com/xixo/xixo/commit/5d75a510c1ef2975dc02a3f4508b21d954c469c6))
* **server:** a recording heard in parts is transcribed part by part, and each line keeps its moment in the whole recording ([62ea6ac](https://github.com/xixo/xixo/commit/62ea6acb38829d685f5292a59ad8eeb233dde2f5))
* **server:** a renamed or touched file in a folder keeps its analysis, and only new bytes are analyzed again ([6be3a64](https://github.com/xixo/xixo/commit/6be3a64e9a2a8e45d441751d524bf5b47e680862))
* **server:** an administrator adds a machine from its description over the API, and the command line signs a person in through xixo ([a2f164d](https://github.com/xixo/xixo/commit/a2f164d903ad9eef4c8e96910a6d4957d1e7baf8))
* **server:** an image built from main holds the mac reader and names its commit, and a timer on the host keeps xixo up to date ([821dd32](https://github.com/xixo/xixo/commit/821dd32d74ead270a550063b3a85140c23de333c))
* **server:** an MCP client in a browser reads the protected resource metadata and calls /mcp from another origin ([1e58e45](https://github.com/xixo/xixo/commit/1e58e45fba795ba0744e3965cbb7aec1ee2d3fc3))
* **server:** every folder a machine shares is in the catalog, with no step to attach it ([01f4817](https://github.com/xixo/xixo/commit/01f481777d43a211a7469fc08fd80095f2066954))
* **server:** failed analyses can be started over, and they wait for the model server before they run ([5d002de](https://github.com/xixo/xixo/commit/5d002deb8ce39f08169dc472451ca4c0d29c81ce))
* **server:** move is an MCP tool of its own, with typed fields, and checks on or stops a move by its run ([fb2fe89](https://github.com/xixo/xixo/commit/fb2fe89e09d63e4329e407d97011dc2e180d5383))
* **server:** the link-up script hands the install to xixo link, and the docs cover linking a machine over ssh ([58b26b8](https://github.com/xixo/xixo/commit/58b26b8e023359115f596811d2c50dbb80747ef2))
* **server:** the tailnet transport, the Tailscale sidecar, and the unlinked-machines list go, since a found model server is attached through the machine ([aa4a3a6](https://github.com/xixo/xixo/commit/aa4a3a65dcf121be82f51e16efde449b50bb4a66))
* **server:** xixo has full access to what a machine shares, and each folder's owner decides whether it is writable ([07576bd](https://github.com/xixo/xixo/commit/07576bdcca41f3ad626302173302f5d3ecbe597a))
* **server:** xixo moves a folder or a selection of files from one machine to another, and removes each original only once its copy's SHA-256 matches ([0e373aa](https://github.com/xixo/xixo/commit/0e373aac654aca3056295771b07e408f0b02dd01))
* **server:** xixo tells an out-of-date xixo link to update to the build it ships, and serves the mac reader and the Linux updater ([820bb37](https://github.com/xixo/xixo/commit/820bb37ca6730eefedcb6a51c3f3f045697fc91b))
* **settings:** Settings &gt; Updates shows what the server runs and asks the updater to update now, pause, resume, roll back, or change channel ([d687e43](https://github.com/xixo/xixo/commit/d687e43663389944cd1eeec5e99587629be0b922))
* **updater:** the updater takes Update now, Pause, Resume, Roll back, and a channel from a request xixo writes ([86922e2](https://github.com/xixo/xixo/commit/86922e2cb06d1de79aa3502b31cc781a626c678b))
* **updater:** xixo-updater keeps a server on the builds CI signed, and rolls back a build that fails ([73a279a](https://github.com/xixo/xixo/commit/73a279a1dd1e6c3a9908ab7fab7f976697594b3f))
* **web:** a machine card lists the folders it shares as the folders in the catalog, with their items and sync state ([5d13329](https://github.com/xixo/xixo/commit/5d13329a894bf6608a20829ec8ef5855ee97fa9e))
* **web:** a machine's card names its xixo link version, says whether it is up to date, and has a switch to pause its updates ([64a3e22](https://github.com/xixo/xixo/commit/64a3e220f9da6580ed06b73916d3e06e1869a22b))
* **web:** a pass waiting for a model server says what it waits for, and its summary step reads as waiting, not failed ([d5861f4](https://github.com/xixo/xixo/commit/d5861f46cd65998b34f51c7f6c1aa3d758dfb538))
* **web:** Move files… on a folder, Move these… in the catalog, and Move to… on a file pick a folder and follow the move ([4a6817e](https://github.com/xixo/xixo/commit/4a6817e1bc6978d286247dd95cd9d42d60ede586))
* **web:** the link-up dialog and a machine asking to link up mark each folder xixo may write into as read and write ([eb379e6](https://github.com/xixo/xixo/commit/eb379e6095ba714498527fd2d9e275fd65d0e964))


### Fixes

* **link:** a hash names the file it read by device and inode, and a write syncs each folder it makes ([4b728de](https://github.com/xixo/xixo/commit/4b728de066bc875f0d5fc1841f8b9e01e800b3e9))
* **link:** a Mac goes back to the last release that connected, since staging no longer removes the release xixo link runs from ([1c736e5](https://github.com/xixo/xixo/commit/1c736e543a932a291d4face5a7472547d066812d))
* **link:** a Mac's link-up command shows its paths from ~, and names Full Disk Access once on a rerun ([1da6cb8](https://github.com/xixo/xixo/commit/1da6cb83bb00f7b6d6436f757fc5b815934527de))
* **link:** a new machine refuses releases older than its own build, and macOS keeps the serial only once a release connects ([6714d10](https://github.com/xixo/xixo/commit/6714d10428d4eb69c94d06242e4a84781be3bd78))
* **link:** a part runs as the system user xixo-link-part, and an unpacked build keeps its modes ([136558d](https://github.com/xixo/xixo/commit/136558db52cdc87332f53602454e579f700288e9))
* **link:** a part's build downloads through a client with no timeout, and its status file is readable by xixo link ([f335bc4](https://github.com/xixo/xixo/commit/f335bc40bd0f53d29466292cfd2677a254dbd02c))
* **link:** a part's builds run from the state directory systemd mounts without exec ([75de9b2](https://github.com/xixo/xixo/commit/75de9b26ebfdfe447a85321a34f37e379028b9a5))
* **link:** a request's deadline is held to one day, and the extraction README names it ([52a05a1](https://github.com/xixo/xixo/commit/52a05a15ba0b4fd253add99e6361554cb5f864e1))
* **link:** a rerun says it restarts xixo link whenever the service is installed, even while xixo link is already restarting into the new binary ([bb7805c](https://github.com/xixo/xixo/commit/bb7805cef6a37031be7328221de4f93b70907c9b))
* **link:** a thumbnail and a preview keep none of the original's EXIF tags or location, and are converted to sRGB ([9a3147c](https://github.com/xixo/xixo/commit/9a3147cd55af65c3bdc2abf84b0fc3676fdc3c34))
* **link:** adding a machine stops before xixo hears of it when sudo has no terminal to ask in, and a machine added again keeps its place ([d17adf4](https://github.com/xixo/xixo/commit/d17adf46f9b2c652fd096c4f64c6ced5b526092e))
* **link:** systemd and the macOS parent give xixo link 15 and 10 seconds to stop, so a restart never waits 90 ([e142652](https://github.com/xixo/xixo/commit/e142652fcbcfbe99af502a7f515aed245488d47d))
* **link:** the epub reader parses HTML with the x/net release that coalesces text nodes in linear time ([d6cd5fa](https://github.com/xixo/xixo/commit/d6cd5fa7dad33ffdb95ba04cee06ceb122d9638b))
* **link:** the link-up command asks systemd as root whether xixo link runs, so a machine without D-Bus does not stop at the last step ([d00fb47](https://github.com/xixo/xixo/commit/d00fb476a9823aaea7d83716b3bcdadc54b822c7))
* **link:** the mac reader follows the link to a shared file it reads in place, so a film's bit rate comes from the film's size ([9efed79](https://github.com/xixo/xixo/commit/9efed791ae15b97b65bbb0dbfbc0691e25fc712e))
* **link:** the models part on macOS makes its own state folder, so Ollama starts ([6680c19](https://github.com/xixo/xixo/commit/6680c19c4bcff3501b53dc25a3b7096a4b66f3cb))
* **link:** the part command reads the part's name before its flags, as the service unit passes them ([edcdffe](https://github.com/xixo/xixo/commit/edcdffef239af61c906c7381aef87a1b2320c720))
* **link:** the part command takes the shared --state flag for the part's own directory instead of defining it twice ([c7ad11e](https://github.com/xixo/xixo/commit/c7ad11e87ae31130ef2302f071502b495cb5919b))
* **link:** xixo link passes requests on to the model server its own part runs ([8368a1c](https://github.com/xixo/xixo/commit/8368a1c8659918a0dcb6907fb95bac730fd2d4bc))
* **link:** xixo link reads spreadsheets with excelize past six advisories, and builds with go1.26.10 ([73a279a](https://github.com/xixo/xixo/commit/73a279a1dd1e6c3a9908ab7fab7f976697594b3f))
* **link:** xixo link stops a request xixo gave up on, and extractions wait in their own queue ([f9b1e58](https://github.com/xixo/xixo/commit/f9b1e58038d347db1a486e606158b918a2ba6f86))
* **link:** xixo link stops within seconds when systemd asks, even in the middle of hashing a large file ([a876291](https://github.com/xixo/xixo/commit/a876291cedf6fab6d5726e0c38dd4105c5facafd))
* **link:** xixo link takes --updates systemd only when systemd runs it on Linux and --updates self only on macOS, and the container beside the server refuses --updates ([217a5ab](https://github.com/xixo/xixo/commit/217a5abe78e922adca217c009d9b943f5e33211d))
* **server:** /favicon.ico serves the xixo icon ([10d4db5](https://github.com/xixo/xixo/commit/10d4db5cbacd886bf284e718917bb8052428630c))
* **server:** a download is picked from a fixed list of the five files xixo serves, so no request parameter names a path ([fdd41b6](https://github.com/xixo/xixo/commit/fdd41b657c6ba030d2c559b2ba1126da9c794a62))
* **server:** a file larger than 4 GB is never lent to another machine, and waits for its own machine with a reason that says so ([db266f2](https://github.com/xixo/xixo/commit/db266f2b333652afaeac13f4b6803f10e88c8f67))
* **server:** a folder file whose time or size changed is hashed within seconds, so an edited copy leaves its twin and a new version joins at once ([f668674](https://github.com/xixo/xixo/commit/f668674864864b46baa3988ea3757b31b53444f8))
* **server:** a folder whose sync failed because its machine went offline syncs again when the machine says hello ([2816e5e](https://github.com/xixo/xixo/commit/2816e5e203a1153a9b544153b18e9c7a7d661c62))
* **server:** a HEAD request to /mcp gets the same 405 as GET, since its own route answers both ([bc7b66d](https://github.com/xixo/xixo/commit/bc7b66d4a28f971a8fc671540c1e131486f8b240))
* **server:** a job that loaded a machine minutes ago reads its latest check-in before calling it offline ([bebff62](https://github.com/xixo/xixo/commit/bebff6264010d0e383f010dcdc2f3113cf14b853))
* **server:** a line an analysis logs twice in one job is kept twice ([6a7bdce](https://github.com/xixo/xixo/commit/6a7bdce2ab8d83e484347641d70e5c1de4bc1f0c))
* **server:** a machine keeps the GPU memory xixo learned when it approved it ([812fe2e](https://github.com/xixo/xixo/commit/812fe2e2d782203f9aa8ae2600bf14d7d32d3c48))
* **server:** a machine lets xixo use the model server its own part runs ([ebe628e](https://github.com/xixo/xixo/commit/ebe628e04ce2e5a6ede5c62481994c2c9fd76665))
* **server:** a model backend's form has a Model field for every role left blank, so saving it keeps the default model ([883c909](https://github.com/xixo/xixo/commit/883c909d5aeb59d1d53e22e6765d3d5344abba99))
* **server:** a move never removes an original that another machine reaches on the same disk ([ab6d80c](https://github.com/xixo/xixo/commit/ab6d80c1b1500a629dad2b1b71b3a26781e13505))
* **server:** a move never removes the last copy of a file, even when two folders share a disk or two moves meet ([cd518ed](https://github.com/xixo/xixo/commit/cd518edd701aed39aae79fa2b4fa7b5adb672257))
* **server:** a move of a large file keeps its exchanges fresh, so the hourly sweep never takes one that is still carrying bytes ([d666b30](https://github.com/xixo/xixo/commit/d666b303d12f576acf05771ec6b4dd57a0d6d261))
* **server:** a subscriptions/listen request gets method not found, where it used to end in a 500 ([5d09121](https://github.com/xixo/xixo/commit/5d09121667f4d7cfb0ebca52811556389f9a2411))
* **server:** a summary cut off by its token budget keeps the entities, summary, and tags the model finished ([2adbf23](https://github.com/xixo/xixo/commit/2adbf23c8674e0c8eab55503d804daccc98ea846))
* **server:** a sync leaves a file whose analysis waits for a machine to wait, instead of cancelling it and queueing it again ([8cdd5b9](https://github.com/xixo/xixo/commit/8cdd5b9c6737a48559f435aa4b37462ae27b9116))
* **server:** a tenant adds the device grant to its masks client before the command line signs someone in ([e8e4dbf](https://github.com/xixo/xixo/commit/e8e4dbf94b3f9304745c28af00f86a0a9507eea8))
* **server:** an analysis waits for a model server on a machine that is asleep, and starts again when the machine says hello ([b31930f](https://github.com/xixo/xixo/commit/b31930fba264600adf403fc49dda18d4dae85505))
* **server:** an analysis waits in the queue however long the queue is, and its deadline starts when it runs ([6064d02](https://github.com/xixo/xixo/commit/6064d023d4d8941d3a3dbdf8a55bcab88591cba2))
* **server:** an image is described rather than transcribed, and an item says why it has no summary when a model could not write one ([3a9d2ce](https://github.com/xixo/xixo/commit/3a9d2cea5afd423e0cf080a6434220b046822a58))
* **server:** boot forgets resources whose type xixo no longer has instead of crashing ([b75fb6e](https://github.com/xixo/xixo/commit/b75fb6ee2850176bf4f9089bd3abc594acac98e8))
* **server:** chat with no model named asks the models part for its default model ([05a5635](https://github.com/xixo/xixo/commit/05a5635f271d72f57261f9562db78cfff107365d))
* **server:** every file is extracted again at its next analysis, so a preview made before EXIF was stripped is replaced ([9bc6990](https://github.com/xixo/xixo/commit/9bc6990ff59a543c35c8c7706b1c406965f2fbbb))
* **server:** every page carries a Content-Security-Policy, so script runs only from xixo and no other site can frame it ([ad3eb90](https://github.com/xixo/xixo/commit/ad3eb905a90e5aea4bd1075d9f8d2934d79ca861))
* **server:** images go only to a model its server says reads them, and every JSON request names its schema so LM Studio takes it ([ab9035c](https://github.com/xixo/xixo/commit/ab9035cdc0beb178bb489f98ed90107a4c8eb0f2))
* **server:** link.sh runs setup, unit, and up from the download it checked, so the updater's user never hands root a binary ([4f4765c](https://github.com/xixo/xixo/commit/4f4765ccce9eb78a80df455ef23a7aa4299632bd))
* **server:** only hashed Vite assets are cached for a year, and the service worker is revalidated on every load ([63c1464](https://github.com/xixo/xixo/commit/63c1464c887d7ef778023f229bb8d9307c5dd68e))
* **server:** rack 3.2.8 and crass 1.0.8 close four rack advisories and a CSS sanitizer bypass ([323549b](https://github.com/xixo/xixo/commit/323549b6443bc95127ab014aabba0097db05549f))
* **server:** routine work asks a thinking model not to think unless its backend says otherwise, so qwen3 summaries get an answer ([d983a19](https://github.com/xixo/xixo/commit/d983a1961b59b86326684790f83cfdca136412b0))
* **server:** the cable listener goes back to listening after its database connection fails ([ab1b444](https://github.com/xixo/xixo/commit/ab1b4449f9f2677617fd49f79e469be6176c488c))
* **server:** the health check reads SOLID_QUEUE_IN_PUMA as a switch, so false means false, and the run budget error says you, since a person's tokens share one budget ([284c084](https://github.com/xixo/xixo/commit/284c084e959d11404afd6a4ae82140aebb505443))
* **server:** the hourly job cleanup and the masks maintenance commands run from the default queue, which a worker always reads ([577f0de](https://github.com/xixo/xixo/commit/577f0de11f64abb31c59036beee7841e3c248b76))
* **server:** the hourly proof mark sweep runs in every tenant ([1855101](https://github.com/xixo/xixo/commit/185510115b842bd78099d51191c00b025d10909d))
* **server:** the proof mark sweep runs outside any tenant, since proof marks belong to none ([260309f](https://github.com/xixo/xixo/commit/260309f6325b8992a2d288ac733f0dabc52a1e89))
* **server:** the scheduler's recurring commands are enqueued again, so finished jobs are cleared every hour ([d6d2d28](https://github.com/xixo/xixo/commit/d6d2d2898e59a3e8c2c8d2fc26edac54dcb12bc9))
* **server:** the session cookie is SameSite=Lax, so a request another site starts never carries it ([5f54156](https://github.com/xixo/xixo/commit/5f54156bbec9a3ce3b3f7be85653320853e6e7e0))
* **server:** the web app manifest is served as application/manifest+json ([13a2d43](https://github.com/xixo/xixo/commit/13a2d43248785f16d6e266467dd0039ee635272f))
* **server:** xixo takes masks 0.12.1 and masks-server 0.10.0, which carry the Stage 1 security fixes ([57900e3](https://github.com/xixo/xixo/commit/57900e387139010037e8e20bb68323369e06d4db))
* **server:** xixo tells xixo link the deadline of each request, and tells it to stop a request xixo gave up on ([d619ba5](https://github.com/xixo/xixo/commit/d619ba56f1f108841113f62ff4791cd42c05681c))
* **server:** xixo waits for a folder file's hash as long as reading a file that size takes, so a large film is not asked for again every minute ([0db485e](https://github.com/xixo/xixo/commit/0db485ea1883d726935842a27ce3850bda3d6e50))
* **updater:** the gate moves a container whose image is gone, keeps a swap going when the updater stops, and says when it is idle ([3fc4f5a](https://github.com/xixo/xixo/commit/3fc4f5a4c43eeccd18473e0a2b726625503a111f))
* **updater:** the status xixo shows is written again after a swap fails, so it never describes the moment before ([44b142f](https://github.com/xixo/xixo/commit/44b142f0d920cd0450f54739e50314c4d949837c))
* **web:** a machine linked before updates is told to run the link-up command once, even when its version matches the build xixo ships ([3446a3b](https://github.com/xixo/xixo/commit/3446a3b63a2898de34afa06057bb85457fa88081))
* **web:** the add-to dialog no longer takes an onAdded callback, since a found model server is attached by the plan ([3c57436](https://github.com/xixo/xixo/commit/3c57436e6fdbbd869cc992af7e12d4b70f7752f9))
* **web:** the catalog and an item's page stay up when an analysis update arrives with nothing in it ([66bb776](https://github.com/xixo/xixo/commit/66bb776e6bec2104287ed2aed9d48083c9205cb9))
* **web:** the catalog shows how many items it holds, not how many rows have loaded ([c634440](https://github.com/xixo/xixo/commit/c6344400daf46d8bb82f07ba38e441df3b19f173))
* **web:** the page shown when a view fails says plainly that only the page failed and what to do next ([86ec095](https://github.com/xixo/xixo/commit/86ec09596391dd0d145c5ec0a554d33728962c75))


### Performance

* **link:** measuring a recording's sound keeps two numbers per audio frame, not every line ffmpeg printed ([e00dd53](https://github.com/xixo/xixo/commit/e00dd53b5c14a5346cff9c40b11feb0e08f24e39))
* **link:** on Linux, xixo link yields the processor and the disk to everything else, and reading a large file no longer pushes other files out of memory ([7a22896](https://github.com/xixo/xixo/commit/7a22896e08da8c639b2e280d72805d5554d496ab))
* **link:** xixo link reads a shared file where it lies, so a film larger than 4 GB is extracted on the machine that shares it ([0dd438c](https://github.com/xixo/xixo/commit/0dd438c9628dd8dabdae0bb96f3c316a2cb8a49e))
* **link:** xixo link remembers the SHA-256 of each large file it hashed, so asking again for an unchanged file reads nothing ([bcaaaa0](https://github.com/xixo/xixo/commit/bcaaaa0f2b9e79ca2131559e239ffa08644d3412))
* **server:** a sync settles each page of unchanged files in one query, so a walk of 5,000 unchanged files takes 0.4 seconds instead of 4.6 ([bfe6a57](https://github.com/xixo/xixo/commit/bfe6a571048230ff544152f73b22a45593565691))
* **server:** a wait for xixo link's answer polls less and less often, down to twice a second ([bcdc2ff](https://github.com/xixo/xixo/commit/bcdc2ff60aeac921d11e16d4f4be9cdf24f4c2c8))


### Documentation

* a guide to moving files between machines, and the move command, mutation, and queue in the reference ([6d77257](https://github.com/xixo/xixo/commit/6d7725705c1cc3032a8689d4a59e8625a39be2ad))
* adding a machine shows the numbered link-up steps, the summary xixo-link status prints, and a Mac rerun that keeps Full Disk Access ([305ba55](https://github.com/xixo/xixo/commit/305ba55684a9ef7c3cef6b98ad9b1b05e9975be2))
* every concept page, guide, and README says what xixo does now, in fewer words ([2300fe7](https://github.com/xixo/xixo/commit/2300fe7ad406e0ee043a34111f4c4fdea6e61780))
* **link:** the README describes the numbered install steps, xixo-link status and stage, the JSON answer to /link, and a Mac rerun that keeps Full Disk Access ([5abe57a](https://github.com/xixo/xixo/commit/5abe57aa0e70725558b109aadd7734a48a14b90d))
* pages, READMEs, and comments no longer claim what xixo stopped doing ([8c60593](https://github.com/xixo/xixo/commit/8c6059356dded7bcb72fb2128aa524a6eb92f7a5))
* prettier reflows the ssh linking prose ([7d018a8](https://github.com/xixo/xixo/commit/7d018a8428d460d43644a4fedf11eddeb11661c8))
* the guides and the link README say how a sync of an unchanged folder reads nothing, and how a renamed or touched file keeps its analysis ([a421940](https://github.com/xixo/xixo/commit/a4219403a4d5347c2564f3a1cb58ca7e00dcc925))
* the guides say a folder a machine shares joins the catalog by itself, and who sees it ([0c85844](https://github.com/xixo/xixo/commit/0c85844cbef47d955f963c9e0223a792b4efabdc))
* the guides say xixo may do everything with what a machine shares, and that a folder is writable when the link-up command names it with :rw ([48efe2a](https://github.com/xixo/xixo/commit/48efe2aae852cff5ec9d57fe61eb8084914c663c))
* the README points to docs.xixo.network and maps the code, and the docs hold the rest ([8459b50](https://github.com/xixo/xixo/commit/8459b50d24350619ab81b5317f3830082c4535ad))
* **updater:** self-hosting sets up xixo-updater in place of the host timer ([7e16cde](https://github.com/xixo/xixo/commit/7e16cde97c5fee69496954845eb108d3d4e6d638))


### Refactoring

* **server:** queue.yml reads the masks worker's process count from EmbeddedIssuer.processes, which keeps the file valid YAML ([a7f2d6f](https://github.com/xixo/xixo/commit/a7f2d6fe83e0913c7f105d6f63910044da5961c3))
* **server:** the built-in masks is chosen once at boot, its masks worker runs only when masks does, and its origin check reuses Tenant.origin_for ([3100b3c](https://github.com/xixo/xixo/commit/3100b3cfef0c24c04fd0de597e6b0462ba9d2f55))

## [0.2.0](https://github.com/xixo/xixo/compare/server-v0.1.1...server-v0.2.0) (2026-10-13)


### Features

* a linked machine offers its files, its extractors, and its model to MCP clients through xixo, and only the tools its own config names ([93956e9](https://github.com/xixo/xixo/commit/93956e9ed9067c19a405045d461591480af8dd3d))
* **agent:** a Mac reads documents, PDFs, images, audio, and video with what macOS ships, Vision reading text in images ([2f99904](https://github.com/xixo/xixo/commit/2f999048886414a21f68c8c7735e7c1215228507))
* **agent:** a machine runs xixo-agent, which enrolls its own key with masks, dials xixo over Action Cable with a DPoP-bound token, reports its health and model servers, and lists and reads only the folders its own configuration shares ([5b96007](https://github.com/xixo/xixo/commit/5b96007fb5aa16ad72c4227f1d913b483496d1ec))
* **agent:** a read can be limited to its first bytes, up to 1 MiB, and then answers with the whole file's size too ([a1fec0f](https://github.com/xixo/xixo/commit/a1fec0f1d218e8ebea57ea2cd07f962f6c60bd0d))
* **agent:** an extraction carries the server's settings for thumbnail and preview widths, animation frames, and how much audio to transcribe ([0eeea35](https://github.com/xixo/xixo/commit/0eeea35f1a78a1838475fa8e7bb8cc1c69b64d1e))
* **agent:** an extraction carries the share of an animation's frames to read, and thumbnails and previews are checked over the corpus, a camera raw's preview included ([747af59](https://github.com/xixo/xixo/commit/747af59d5c083e77444b097c51d58c01df39257f))
* **agent:** an unenrolled agent exits with status 78 and stays stopped, and its unit runs in a tighter sandbox ([dd90a41](https://github.com/xixo/xixo/commit/dd90a41f039218d26d2485d128f19055fdb8a78c))
* **agent:** the agent extracts text, data, calendars, contacts, passes, and anything else the way the server's analyzers did, and reads metadata and renders thumbnails and previews for every file ([9dc837c](https://github.com/xixo/xixo/commit/9dc837ce57633261aafc6bcb51d546ed6fdb46c6))
* **agent:** the agent fetches an upload from xixo over HTTPS with its own token and a fresh proof, and put frames are gone ([7a21592](https://github.com/xixo/xixo/commit/7a2159267527000652fefd0d22190e0d9b834cc4))
* **agent:** the agent has an extraction framework: extractors register by name in xixo's analyzer order, each says which programs it needs, and every program runs under a deadline, a 4 GiB data limit, and a process-group kill ([0a3efc0](https://github.com/xixo/xixo/commit/0a3efc0353791ee526b9ad894a41480a01e9248b))
* **agent:** the agent reads media, email, epub books, and spreadsheets: a recording's probe, loudness, and silences with a 16 kHz wav for transcription and frames for scene captions, a message's headers, thread, quoted history, and attachments as children, a book's details and chapters, and a workbook's sheets, tables, and rows ([92b2a68](https://github.com/xixo/xixo/commit/92b2a68d0b7915993bd91937b60fdd77826ebc0f))
* **agent:** the agent reads pdfs, office documents, and images: a pdf's text layer with OCR when it is sparse, a document's own headings and tables, and an image's size, spread, frames, location, and text, with raw photographs developed in its work dir ([fb7f494](https://github.com/xixo/xixo/commit/fb7f49415388d277a166c89df6b46471326998b9))
* **agent:** the agent reports the SHA-256 and size of what it reads with each extraction, and answers a hash request without sending any of the file's bytes ([caacf1f](https://github.com/xixo/xixo/commit/caacf1f628f008d717124d9b340108c3ba56fe53))
* **agent:** the agent runs on macOS as a launch agent, with extraction programs under sandbox-exec ([00465e7](https://github.com/xixo/xixo/commit/00465e73ec0b95b896cb42f1a13534400134858c))
* **agent:** xixo sends a file to the agent in pieces and asks it to extract an upload or a shared file, and the agent streams back each file it makes and then the steps, and says in its hello which extractors it can run ([bb2381f](https://github.com/xixo/xixo/commit/bb2381ffd8f4a8cb66585f29ef7ae063f721413f))
* **link:** a machine asking to link up says who runs it, its system and hardware, its disks, addresses, version, and the model servers it found ([fa79c51](https://github.com/xixo/xixo/commit/fa79c51db3ad2c9f85b41b10fea1fffd3a42caf2))
* **link:** xixo link links up with one command and an approval in the browser, and xixo sets what it may do ([7909012](https://github.com/xixo/xixo/commit/7909012c10a47ee83a1dee0d07ecf6064d39c5ec))
* **link:** xixo link on a Mac restarts by itself once macOS grants it Full Disk Access, so a shared Desktop or Documents starts reading without a command ([19872e0](https://github.com/xixo/xixo/commit/19872e0bc5ab85ad637252edc139e9f6d25a72b8))
* **link:** xixo link passes xixo's requests on to a model server on the machine, so one listening only on 127.0.0.1 still answers xixo ([ce112e0](https://github.com/xixo/xixo/commit/ce112e0d8d47b798a5e4bc602c418ec912882cd6))
* **link:** xixo link says what kind of machine it is and names a Mac's model, and reports a model server that answers only on the machine without an address ([82f38ef](https://github.com/xixo/xixo/commit/82f38ef445fd3a907438a7604fbb8a4476e2085a))
* **link:** xixo link watches its shared folders and tells xixo which paths changed ([692e281](https://github.com/xixo/xixo/commit/692e281fa0a7fd41f92b32fb17ad02a1ecb60fe3))
* **server:** a change xixo link reports in a shared folder is synced within seconds, path by path ([aa470eb](https://github.com/xixo/xixo/commit/aa470eb6e3df262540d2440d8da97af33eca22e9))
* **server:** a filesystem resource is a folder on a machine that its agent reads, and writes when the machine marks the folder writable ([7a3d5b9](https://github.com/xixo/xixo/commit/7a3d5b96651b7d6054a82f7005a64dfee57fd763))
* **server:** a machine is attached over SSH, xixo installs and enrolls its agent, and the agent's folders sync through a broker that asks it anything and streams bytes both ways ([e558c67](https://github.com/xixo/xixo/commit/e558c67d3ad2c50ea7bee894badb87c2a7cabfd4))
* **server:** a machine links up by running the install itself, with a single-use code that names its client to xixo ([ee6548b](https://github.com/xixo/xixo/commit/ee6548b6bf1ad919673d5e3182414aa5f4ddae5b))
* **server:** a machine links up with one command and an administrator's approval, and its access is changed any time on its card ([3f41089](https://github.com/xixo/xixo/commit/3f410892c30a6360c852f06af06ca2aa698d9f2c))
* **server:** a machine's agent sees only the folders it shares, because its unit empties /home, /root, /srv, /mnt, /media, /opt, and /var/lib and mounts each shared folder back read-only ([c3dd61a](https://github.com/xixo/xixo/commit/c3dd61aecefdf446d2145095c4baa7db5ea55a31))
* **server:** a machine's install puts the extraction programs on it with apt, a machine can lend files it cannot read to the server, and its card says which kinds it cannot read ([372b5df](https://github.com/xixo/xixo/commit/372b5df84817771df256b8262e6c0f6740ffa1f6))
* **server:** a model server added with no models picked answers with the first chat model it serves, so adding Ollama or LM Studio works in one click ([58ffdbf](https://github.com/xixo/xixo/commit/58ffdbf90b4b8950f171ade99db4bb45b85e51e0))
* **server:** a model server on a linked machine is reached through xixo link on it, and shows its machine offline instead of not working ([b179d87](https://github.com/xixo/xixo/commit/b179d87aef95e5e8af1bffb64da548e5ed18e880))
* **server:** a request to link up keeps what the machine says about itself, and says whether it came from the approver's address ([e4190ac](https://github.com/xixo/xixo/commit/e4190ac836ce1d6f109e8e01d1f6a2deb8a79da5))
* **server:** any linked machine that reads for others reads files for the rest, and a file no machine can read now waits for one instead of failing ([f10e75e](https://github.com/xixo/xixo/commit/f10e75e44c0a0fc40606a266b21898a072c93e66))
* **server:** each resource names the machine it lives on, and a machine's model servers say where xixo reaches them ([af9ba49](https://github.com/xixo/xixo/commit/af9ba494d7f0427ac2bf6db438ea6a45abd3c462))
* **server:** every file is read by a xixo agent, on the machine that holds it or beside the server, and the server keeps only what needs a model or the catalog ([7ed0027](https://github.com/xixo/xixo/commit/7ed002781aeaa8bfaf49ce384b0884773ab0da47))
* **server:** installing on a Mac that shares Desktop, Documents, or Downloads opens Full Disk Access and shows xixo-link in Finder, ready to drag in ([7cc4567](https://github.com/xixo/xixo/commit/7cc4567da40147c753cd999a8ba807942bd454cb))
* **server:** putting a machine away unenrolls it in masks and hangs up its agent at once, and installing again unenrolls the earlier client first ([0415756](https://github.com/xixo/xixo/commit/0415756de9921f09d24715b86238f72e5466f87e))
* **server:** the person who sets xixo up is its administrator from their first sign-in, and xixo names itself in lowercase to masks ([cb4d863](https://github.com/xixo/xixo/commit/cb4d863dfd059541752c211937bb99f067c0c264))
* **server:** xixo serves its own masks at /id unless MASKS_ISSUER_TEMPLATE names one, so a self-hosted install signs people in with no second server ([4404f4d](https://github.com/xixo/xixo/commit/4404f4de85aa2b4a4dc0973b483e0fdcc44772d8))
* **web:** a Linux machine that links itself up installs the programs that read files with apt, unless asked not to ([7736273](https://github.com/xixo/xixo/commit/77362739bdd38a4584b71340c00bb694c0d8abee))
* **web:** a Mac links up with its own commands, installing the agent in its Library and starting it as a launch agent ([276284b](https://github.com/xixo/xixo/commit/276284b6be8334f7623d5b914f05b1194057228e))
* **web:** a model server that answers only on its machine can be added from the machine's card, and xixo reaches it through xixo link ([a395495](https://github.com/xixo/xixo/commit/a39549525785f0d8c51a386de72afbe8f9818b4e))
* **web:** a parked pass says what it waits for, and each machine's card counts the files waiting for it ([d8ec043](https://github.com/xixo/xixo/commit/d8ec043bc4452ffaec553e55ce06489aa7f432bf))
* **web:** approving a machine shows its code large to check, then Approved, Linked up, and Connected as each happens ([48bb594](https://github.com/xixo/xixo/commit/48bb59446091ee1f37a87ee5b9ff6df5372d5be7))
* **web:** each machine's icon shows what kind of machine it is with its system's badge, and a model server that answers only on its machine says so instead of offering Add ([fb2e903](https://github.com/xixo/xixo/commit/fb2e903dfff5620f421ad20f9fb31cf48c14a4b5))
* **web:** each step of getting set up names what took care of it and links there ([7897914](https://github.com/xixo/xixo/commit/7897914868d3a2b29b03762f8eb85fb40754647e))
* **web:** linking up a machine is one line to copy and an Approve button, and each machine's card sets what xixo may do with it ([5dee61b](https://github.com/xixo/xixo/commit/5dee61b438e7e6937892f1457cddfec93c4b319f))
* **web:** linking up uses the xixo mark as its icon, and its two halves slide together into the mark as a machine links up ([e1c635a](https://github.com/xixo/xixo/commit/e1c635ae8415d6f887fbf41fd9eea142a735d17b))
* **web:** Resources leads with machines and a Link up panel, and every card says what a resource does for you ([8cdcf2f](https://github.com/xixo/xixo/commit/8cdcf2fffa9db61869d31d8b9ee27ff2bb7ee5e8))
* **web:** the approval page is titled with the machine's name and leads with its system, then lists its folders, account, hardware, addresses, and where it asked from ([ff150bb](https://github.com/xixo/xixo/commit/ff150bb362c012d6396a8d4de5bb3f458e8908b3))
* **web:** the button that approves a machine says Approve, since the heading already names it ([dd47d71](https://github.com/xixo/xixo/commit/dd47d710ab3529902ce070f8f0e399048b22b151))
* **web:** the page that approves a machine is centered, with the card's name, code, buttons, and steps centered in it ([9067e84](https://github.com/xixo/xixo/commit/9067e84598e264bcc37807b0e6bff760fccda643))
* **web:** the Resources page is a card per machine, holding what lives on it or is reached from it, and adding starts from a machine ([c8613b3](https://github.com/xixo/xixo/commit/c8613b321b762adcc9dc796e6c3289896494e202))


### Fixes

* **agent:** a machine installed over SSH writes the folders it marks writable, waits for its clock, works in a folder on disk, and converts office documents under its sandbox ([19578a8](https://github.com/xixo/xixo/commit/19578a87bea6ad48da48b6bbcd0e1ce8d8388ca0))
* **agent:** a machine's bytes leave it only when its config lends them, a refused assertion is retried, and extraction is bounded in time, disk, and memory ([80b0c50](https://github.com/xixo/xixo/commit/80b0c50bcd7626b2fb17815b6b9dd34f97789357))
* **agent:** a one-pixel image has no spread instead of an error, a raw that will not develop keeps its tagged size and location, and LibreOffice converts a hard link or copy into its own output folder and says what it printed when no pdf appears ([41e242e](https://github.com/xixo/xixo/commit/41e242e0b055c00548590323b5a8131938e850f3))
* **agent:** a program's data limit is set by sh just before it starts, so the race-instrumented tests pass, and exiftool gets 6 GiB, since its zip reader reserves about 5 GiB for a zip64 header's placeholder size and failed on every office file and book under 4 GiB ([5719433](https://github.com/xixo/xixo/commit/571943307b6a425473f7ae7ba85498d45287c872))
* **agent:** an agent xixo refuses at every connection for ten minutes stops as withdrawn, so the container beside the server enrolls again ([920cd4d](https://github.com/xixo/xixo/commit/920cd4d1c2595aed833351c4970db00c32798221))
* **agent:** the agent opens its next connection before its token expires and finishes old work there, leaves out names that are not UTF-8, and stops sharing a folder that now leads elsewhere ([e0bcbdc](https://github.com/xixo/xixo/commit/e0bcbdc7c4544964aaeb6017dc8d5a163800b841))
* **link:** when xixo answers with an error page, xixo link names only the status instead of printing the page ([b8a3324](https://github.com/xixo/xixo/commit/b8a3324a145861268ad26c09a80ca8ec689e3e5a))
* **link:** xixo link links itself up with its own token, and stops only when xixo says no machine is enrolled as it ([aab6140](https://github.com/xixo/xixo/commit/aab6140ebd6e207aa4801319af59486bf1519e39))
* **server:** a DPoP proof is good once across every process, kept in proof_marks ([fcbbea2](https://github.com/xixo/xixo/commit/fcbbea2f2ac77817e33a50df79ec1b47fc508aca))
* **server:** a file on a machine never crosses to xixo for its digest or its analysis: its agent reports the SHA-256, its own agent alone reads it, and the same file on two machines still becomes one item ([4f74d55](https://github.com/xixo/xixo/commit/4f74d554d4acd79ef504abbda8db514e6eef0283))
* **server:** a full sync that finds nothing where it found files calls nothing gone, and a folder its machine stopped sharing says so on its card ([e412eb8](https://github.com/xixo/xixo/commit/e412eb8da4b4b8c24eca6915042ec54467207264))
* **server:** a Mac loads xixo link even while the old copy is still stopping, a new machine is named without .local, and it keeps the system, model, and kind it linked up with ([633197a](https://github.com/xixo/xixo/commit/633197a9291d6a368bae7326439cce85b8f87f0a))
* **server:** a Mac starts xixo link as soon as it links up, and a release without a mac reader prints no curl error ([dd509b3](https://github.com/xixo/xixo/commit/dd509b3616bdea10dcc01126ea35e56d7e2d5d43))
* **server:** a machine links up with its own DPoP-bound token beside the code, and xixo tells xixo link plainly when it knows no machine for its client ([e6eb280](https://github.com/xixo/xixo/commit/e6eb280727b4fe2095fd6f3f37c9a09cc51a9694))
* **server:** a machine reached outside a tailnet is installed only against a host key it was given, and the client an install enrolls is kept even when the install fails afterward ([2caa398](https://github.com/xixo/xixo/commit/2caa398e3d9e13a29b3fc8510a3e032df0779ecc))
* **server:** a machine's download is chosen from the builds xixo holds, and the resources reference names :rw ([1584e57](https://github.com/xixo/xixo/commit/1584e574149187c6f5b01516602b5dc8516bfcba))
* **server:** a machine's files answer only its operators, one long call waits on it at a time, and write and chat count as reaching outward ([73fed50](https://github.com/xixo/xixo/commit/73fed501511ed5a527bfb7f6d695ad1ca24efe6a))
* **server:** a machine's socket belongs to the client that opened it, and a client the machine was enrolled past is hung up ([38be23f](https://github.com/xixo/xixo/commit/38be23f5f9186b04f8b146685c0c11ece578a863))
* **server:** a machine's SSH key goes when it is put away, a machine put away mid-install unenrolls its new client, and masks is asked before the row changes ([33a19fb](https://github.com/xixo/xixo/commit/33a19fb2631aed143f036358d85d0b64ac6ee781))
* **server:** dev serves xixo link for macOS too, so a Mac can link up to a dev xixo ([22e8118](https://github.com/xixo/xixo/commit/22e81181e2dd6b335170e504392825259cdd44f4))
* **server:** installing a machine again keeps only the standard tools, and never extract_unsandboxed ([39f1f95](https://github.com/xixo/xixo/commit/39f1f954d1c3fad4ab068c189fd4c64173089a0a))
* **server:** live updates reach a signed-in browser, whose tokens the socket now reads from the session in the cache ([857a019](https://github.com/xixo/xixo/commit/857a019653e8825a66ab3eb9c287d4c82d5aa482))
* **server:** live updates reach the browser again, because each one loads its record inside the subscriber's tenant ([8122059](https://github.com/xixo/xixo/commit/81220597e1d49c1fb0a9314ffaf350a91a93378c))
* **server:** only an administrator reaches a folder through a machine, and each folder on a machine is held for one owner ([c21ba69](https://github.com/xixo/xixo/commit/c21ba694eaacdbedb7fb5ac0a60af16eaff6f094))
* **server:** the agent beside the server is bound as soon as it first knocks, and a tenant not yet connected to masks is passed over ([266d607](https://github.com/xixo/xixo/commit/266d607fb52086b3c400431aedbad349c69e0374))
* **server:** the agent beside the server is bound only to a client a token xixo just handed it made, and never to one another machine is enrolled as ([7170c96](https://github.com/xixo/xixo/commit/7170c968975d93486a5d403a77c8ec5a653e0196))
* **server:** the agent beside the server reads healthy once it connects, and a failed check says what happened without an exception's class name ([9000f11](https://github.com/xixo/xixo/commit/9000f119893f7bf9673e4cfc85a9ccee7d00f75c))
* **server:** the broker answers a caller inside a transaction, holds an upload for the agent to fetch over HTTPS, and keeps every chunk however frames arrive ([b3115d1](https://github.com/xixo/xixo/commit/b3115d1f56c5d4f3cfb069dde4008ca87eff7d50))
* **server:** the built-in masks runs on masks 0.11 and masks-server 0.8, which carry Masks::Client.embed and the engine's page assets ([5c84205](https://github.com/xixo/xixo/commit/5c842054cb22b6b43736b0dbb5f8d37c6a04b256))
* **server:** the exchange sweeper keeps an agent's questions for two hours, past the longest a write through a machine can wait ([40402a8](https://github.com/xixo/xixo/commit/40402a8344f9b9fa94a3ec343a4c531f5779070b))
* the mac reader's architecture check names the file before -verify_arch, as lipo requires ([2022fb2](https://github.com/xixo/xixo/commit/2022fb22d0ee1b2939641bc50004bf86c7857f3e))
* **web:** a Mac that links itself up gets the mac reader of the server's own release, checked against its SHA-256 ([fb41472](https://github.com/xixo/xixo/commit/fb4147290858f8a5d608fee27899d226517db84d))
* **web:** a machine that goes offline keeps a calm card and says when it was last seen ([9d9982c](https://github.com/xixo/xixo/commit/9d9982c0df7fb36af40a0af17c72ca1947258956))
* **web:** a machine that links itself up writes the tools it offers and the folders it may write into ([1cd4827](https://github.com/xixo/xixo/commit/1cd482774c46b03d7c740ff788867caa34f75332))
* **web:** linking up a machine is a tile among the machines, and what it gives is said in the dialog where you decide ([99ca8d7](https://github.com/xixo/xixo/commit/99ca8d7d11adb21ab3c86af3e706c5338442fca1))
* **web:** the catalog, an item's passes, and runs survive a subscription's first, empty answer now that live updates reach the browser ([6192a3e](https://github.com/xixo/xixo/commit/6192a3e4e1525a630a6fdfdab32cbe6b64ed732a))
* **web:** the link-up commands ask for the code without leaving it in shell history and link up through xixo link, and subscriptions skip empty results and pass errors on ([7ed0088](https://github.com/xixo/xixo/commit/7ed00881c15ffebb5a61575b768e85bb867d2abc))


### Performance

* the server image builds its bundled agents on the build machine, so a cross-platform build compiles Go natively instead of under emulation ([87364aa](https://github.com/xixo/xixo/commit/87364aa5caf94b4ba1a468fc44e9cb5a535a4de3))


### Documentation

* a machine installed over SSH marks a folder writable with :rw, keeps its tools on a second install, and is removed with five commands ([66cffda](https://github.com/xixo/xixo/commit/66cffda33cbb35b0c8b4d8aa417b726f70f2f822))
* adding a machine is one command and an approval, and its access is chosen on its card ([1b13f65](https://github.com/xixo/xixo/commit/1b13f6533f1fde135aa63833b20320855858e4eb))
* Reference has a Development page with every ./dev command and flag, the test suites, and the dev stack's ENV vars ([4bfdf2e](https://github.com/xixo/xixo/commit/4bfdf2ede21992aa3935f4737a145a3799e9dc79))
* the Resources page and attaching are described machine by machine ([e3da20f](https://github.com/xixo/xixo/commit/e3da20f851685c3e21ded25af131662c989b4a2f))
* xixo is written in lowercase everywhere people read it ([e19f7c6](https://github.com/xixo/xixo/commit/e19f7c6fa35b868a328496574212cd8a5c00572a))


### Refactoring

* **link:** one head reader, one nesting rule, one lock on the wire, and OCR in batches of eight pages ([93251f2](https://github.com/xixo/xixo/commit/93251f26628f63dfb198cdb31f173b7fd4f2903c))
* **server:** the first administrator's sign-in reads the tenant the request already holds, and the fake disk passes its keywords straight through ([9bd0883](https://github.com/xixo/xixo/commit/9bd0883ced42b9f0340e87c92b7324316a63d05e))
* the program on each machine is xixo link, and the resource it attaches is a machine ([8fda7a0](https://github.com/xixo/xixo/commit/8fda7a06e20d745cf764e42d60016cfa6193b2b6))

## [0.1.1](https://github.com/xixo/xixo/compare/server-v0.1.0...server-v0.1.1) (2026-10-11)


### Performance

* a catalog page, a search, and an item's page cost the same queries however many rows they hold, a resource's item count is batched, a run's log keeps following after the list refetches, Relate reports a change however it closes, and the offline page keeps its icon ([c07a0c8](https://github.com/xixo/xixo/commit/c07a0c889654a09a89a71b158dee72395bb6f54c))


### Refactoring

* run history subscribes only while a run is running and an open log follows its own run, the checklist reads Catalog's settings and is not asked for once hidden, health checks live in one model with one worker threshold, and the offline worker caches only its page ([0de2b68](https://github.com/xixo/xixo/commit/0de2b68fd0e2a0410190030667e680e748c9e638))

## 0.1.0 (2026-10-11)


### Features

* **server:** the server is released with a version, a changelog, and an image tagged with that version, and an upgrade starts with a backup ([c5aa88c](https://github.com/xixo/xixo/commit/c5aa88ccc6479c929853843c594c37b3da08f2cc))
