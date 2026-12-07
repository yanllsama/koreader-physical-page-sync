--[[--
    1-physical-page-sync-lang.lua
    KOReader User Patch — Multi-Language Pack (8 Latin-script languages)

    Dynamically translates all UI strings of '2-physical-page-sync.lua' in memory
    without modifying the English patch file:
    - Supported languages:
        tr (Turkish), es (Spanish), fr (French), de (German),
        pt (Portuguese), it (Italian), pl (Polish), nl (Dutch)
    - Automatically follows KOReader's active interface language.
    - Falls back to original English strings for any other language.
--]]--

local logger = require("logger")
local GetText = require("gettext")

local LANG_DICTS = {
    -- =========================================================================
    -- Turkish (Türkçe)
    -- =========================================================================
    tr = {
        ["⚙️ Physical Page Sync"] = "⚙️ Fiziksel Sayfa Eşitleme",
        ["Physical Page Sync Settings"] = "Fiziksel Sayfa Sayısı Ayarları",
        ["Active"] = "Aktif",
        ["Active (On / Off)"] = "Aktif (Açık / Kapalı)",
        ["On"] = "Açık",
        ["Off"] = "Kapalı",
        ["Lock Font Size"] = "Puntoyu Kilitle",
        ["🔒 Lock Font Size"] = "🔒 Puntoyu Kilitle",
        ["Enter Page Count"] = "Sayfa Sayısı Gir",
        ["Enter Page Count (%d)"] = "Sayfa Sayısı Gir (%d)",
        ["Enter"] = "Gir",
        ["Reset Settings"] = "Ayarları Sıfırla",
        ["Reset"] = "Sıfırla",
        ["Calculate & Save"] = "Hesapla ve Kaydet",
        ["Physical Page Count"] = "Fiziksel Sayfa Sayısı",
        ["Select Font Size"] = "Yazı Boyutu (Punto) Seçin",
        ["Save & Continue"] = "Kaydet ve Devam Et",
        ["Cancel"] = "İptal",
        ["Yes, Reset"] = "Evet, Sıfırla",
        ["Yes, Set Up"] = "Evet, Kur",
        ["Not Now"] = "Şimdi Değil",
        ["Don't Ask Again"] = "Bu Kitapta Sorma",
        ["Yes, Continue"] = "Evet, Devam Et",
        ["No, Adjust Font"] = "Hayır, Punto Seç",
        ["Would you like to set up Physical Page Sync for this book?"] =
            "Bu kitap için fiziksel sayfa eşitlemesi yapmak ister misiniz?",
        ["Have you set your preferred font size for this book?"] =
            "Bu kitap için yazı boyutunu (puntayı) istediğin gibi ayarladın mı?",
        ["Updating font size for physical page count. Please wait..."] =
            "Fiziksel sayfa sayısı için yazı boyutu güncelleniyor. Lütfen bekleyiniz...",
        ["Updating screen layout for physical page count. Please wait..."] =
            "Fiziksel sayfa sayısı için ekran düzeni güncelleniyor. Lütfen bekleyiniz...",
        ["Physical page ratio updated: %.2f screens/page"] =
            "Fiziksel sayfa oranı güncellendi: %.2f ekran/sayfa",
        ["Physical Page Sync is only for reflowable books (EPUB, etc.), not PDF."] =
            "Fiziksel Sayfa Eşitleme sadece akışkan kitaplar (EPUB vb.) içindir, PDF desteklenmez.",
        ["Please set the module to 'Active' first."] =
            "Lütfen önce modülü 'Aktif' konuma getirin.",
        ["🔒 Font size locked! (Physical page sync active)\nUnlock Font Size to change."] =
            "🔒 Punto kilitli! (Fiziksel sayfa eşitleme aktif)\nDeğiştirmek için Punto Kilidini kapatın.",
        ["🔒 Font size is locked!\nUnlock 'Lock Font Size' first to enter or refresh page count."] =
            "🔒 Punto kilidi aktif!\nYeni sayfa sayısı girmek veya yenilemek için önce Punto Kilidini kapatın.",
        ["Font Size Locked!\nPhysical page layout protected against accidental changes."] =
            "Punto Kilitlendi!\nFiziksel sayfa düzeni yanlışlıkla değişmeye karşı korundu.",
        ["Font Size Unlocked.\nYou can now change font size or enter a new page count."] =
            "Punto Kilidi Açıldı.\nArtık puntoyu değiştirebilir veya yeni sayfa sayısı girebilirsiniz.",
        ["Fixed pages locked!\nRatio: %.2f taps per page.\nFont auto-locked."] =
            "Fiziksel sayfalar eşitlendi!\nOran: sayfa başına %.2f ekran.\nPunto otomatik kilitlendi.",
        ["Module Disabled.\nReverted to original settings."] =
            "Modül Kapatıldı.\nOrijinal ayarlara dönüldü.",
        ["Module Enabled.\nPhysical page sync restored."] =
            "Modül Açıldı.\nFiziksel sayfa eşitlemesi geri yüklendi.",
        ["Module Enabled.\nEnter physical page count to sync."] =
            "Modül Açıldı.\nEşitlemek için sayfa sayısını girin.",
        ["All physical page settings for this book will be cleared and KOReader defaults restored.\n\nAre you sure?"] =
            "Bu kitap için tüm fiziksel sayfa ayarları silinecek ve KOReader varsayılanlarına dönülecek.\n\nEmin misiniz?",
        ["Everything reset!"] = "Tüm ayarlar sıfırlandı!",
        ["⚠️ Only available while reading a book."] = "⚠️ Sadece kitap okurken kullanılabilir.",
        ["Reading statistics enabled."] = "Okuma istatistikleri açıldı.",
        ["Reading statistics disabled."] = "Okuma istatistikleri kapatıldı.",
    },

    -- =========================================================================
    -- Spanish (Español)
    -- =========================================================================
    es = {
        ["⚙️ Physical Page Sync"] = "⚙️ Sincronización de Páginas Físicas",
        ["Physical Page Sync Settings"] = "Ajustes de Páginas Físicas",
        ["Active"] = "Activo",
        ["Active (On / Off)"] = "Activo (Sí / No)",
        ["On"] = "Sí",
        ["Off"] = "No",
        ["Lock Font Size"] = "Bloquear Tamaño de Fuente",
        ["🔒 Lock Font Size"] = "🔒 Bloquear Tamaño de Fuente",
        ["Enter Page Count"] = "Introducir N.º de Páginas",
        ["Enter Page Count (%d)"] = "Introducir N.º de Páginas (%d)",
        ["Enter"] = "Introducir",
        ["Reset Settings"] = "Restablecer Ajustes",
        ["Reset"] = "Restablecer",
        ["Calculate & Save"] = "Calcular y Guardar",
        ["Physical Page Count"] = "Número de Páginas Físicas",
        ["Select Font Size"] = "Seleccionar Tamaño de Fuente",
        ["Save & Continue"] = "Guardar y Continuar",
        ["Cancel"] = "Cancelar",
        ["Yes, Reset"] = "Sí, Restablecer",
        ["Yes, Set Up"] = "Sí, Configurar",
        ["Not Now"] = "Ahora No",
        ["Don't Ask Again"] = "No Volver a Preguntar",
        ["Yes, Continue"] = "Sí, Continuar",
        ["No, Adjust Font"] = "No, Ajustar Fuente",
        ["Would you like to set up Physical Page Sync for this book?"] =
            "¿Deseas configurar la sincronización de páginas físicas para este libro?",
        ["Have you set your preferred font size for this book?"] =
            "¿Ya has ajustado el tamaño de fuente preferido para este libro?",
        ["Updating font size for physical page count. Please wait..."] =
            "Actualizando tamaño de fuente para el conteo de páginas físicas. Por favor, espera...",
        ["Updating screen layout for physical page count. Please wait..."] =
            "Actualizando el diseño de pantalla para el conteo de páginas físicas. Por favor, espera...",
        ["Physical page ratio updated: %.2f screens/page"] =
            "Proporción de páginas físicas actualizada: %.2f pantallas/página",
        ["Physical Page Sync is only for reflowable books (EPUB, etc.), not PDF."] =
            "La sincronización de páginas físicas es solo para libros adaptables (EPUB, etc.), no PDF.",
        ["Please set the module to 'Active' first."] =
            "Activa primero el módulo.",
        ["🔒 Font size locked! (Physical page sync active)\nUnlock Font Size to change."] =
            "🔒 ¡Tamaño de fuente bloqueado! (Sincronización activa)\nDesbloquéalo para cambiarlo.",
        ["🔒 Font size is locked!\nUnlock 'Lock Font Size' first to enter or refresh page count."] =
            "🔒 ¡El tamaño de fuente está bloqueado!\nDesbloquea el tamaño de fuente primero para cambiar el número de páginas.",
        ["Font Size Locked!\nPhysical page layout protected against accidental changes."] =
            "¡Tamaño de fuente bloqueado!\nEl diseño de páginas físicas queda protegido frente a cambios accidentales.",
        ["Font Size Unlocked.\nYou can now change font size or enter a new page count."] =
            "Tamaño de fuente desbloqueado.\nAhora puedes cambiar la fuente o introducir un nuevo número de páginas.",
        ["Fixed pages locked!\nRatio: %.2f taps per page.\nFont auto-locked."] =
            "¡Páginas físicas fijadas!\nProporción: %.2f pantallas por página.\nFuente bloqueada automáticamente.",
        ["Module Disabled.\nReverted to original settings."] =
            "Módulo desactivado.\nSe restauraron los ajustes originales.",
        ["Module Enabled.\nPhysical page sync restored."] =
            "Módulo activado.\nSincronización de páginas físicas restaurada.",
        ["Module Enabled.\nEnter physical page count to sync."] =
            "Módulo activado.\nIntroduce el número de páginas físicas para sincronizar.",
        ["All physical page settings for this book will be cleared and KOReader defaults restored.\n\nAre you sure?"] =
            "Se borrarán todos los ajustes de páginas físicas de este libro y se restaurarán los valores predeterminados.\n\n¿Estás seguro?",
        ["Everything reset!"] = "¡Todo restablecido!",
        ["⚠️ Only available while reading a book."] = "⚠️ Solo disponible mientras lees un libro.",
        ["Reading statistics enabled."] = "Estadísticas de lectura activadas.",
        ["Reading statistics disabled."] = "Estadísticas de lectura desactivadas.",
    },

    -- =========================================================================
    -- French (Français)
    -- =========================================================================
    fr = {
        ["⚙️ Physical Page Sync"] = "⚙️ Sync Pages Physiques",
        ["Physical Page Sync Settings"] = "Paramètres des Pages Physiques",
        ["Active"] = "Actif",
        ["Active (On / Off)"] = "Actif (Oui / Non)",
        ["On"] = "Oui",
        ["Off"] = "Non",
        ["Lock Font Size"] = "Verrouiller la Police",
        ["🔒 Lock Font Size"] = "🔒 Verrouiller la Police",
        ["Enter Page Count"] = "Saisir le Nombre de Pages",
        ["Enter Page Count (%d)"] = "Saisir le Nombre de Pages (%d)",
        ["Enter"] = "Saisir",
        ["Reset Settings"] = "Réinitialiser",
        ["Reset"] = "Réinitialiser",
        ["Calculate & Save"] = "Calculer et Enregistrer",
        ["Physical Page Count"] = "Nombre de Pages Physiques",
        ["Select Font Size"] = "Choisir la Taille de Police",
        ["Save & Continue"] = "Enregistrer et Continuer",
        ["Cancel"] = "Annuler",
        ["Yes, Reset"] = "Oui, Réinitialiser",
        ["Yes, Set Up"] = "Oui, Configurer",
        ["Not Now"] = "Pas Maintenant",
        ["Don't Ask Again"] = "Ne Plus Demander",
        ["Yes, Continue"] = "Oui, Continuer",
        ["No, Adjust Font"] = "Non, Régler la Police",
        ["Would you like to set up Physical Page Sync for this book?"] =
            "Voulez-vous configurer la synchronisation des pages physiques pour ce livre ?",
        ["Have you set your preferred font size for this book?"] =
            "Avez-vous déjà réglé votre taille de police préférée pour ce livre ?",
        ["Updating font size for physical page count. Please wait..."] =
            "Mise à jour de la taille de police pour les pages physiques. Veuillez patienter...",
        ["Updating screen layout for physical page count. Please wait..."] =
            "Mise à jour de la mise en page pour les pages physiques. Veuillez patienter...",
        ["Physical page ratio updated: %.2f screens/page"] =
            "Ratio de pages physiques mis à jour : %.2f écrans/page",
        ["Physical Page Sync is only for reflowable books (EPUB, etc.), not PDF."] =
            "La synchronisation des pages physiques concerne uniquement les livres fluides (EPUB, etc.), pas les PDF.",
        ["Please set the module to 'Active' first."] =
            "Veuillez d'abord activer le module.",
        ["🔒 Font size locked! (Physical page sync active)\nUnlock Font Size to change."] =
            "🔒 Taille de police verrouillée ! (Sync active)\nDéverrouillez-la pour la modifier.",
        ["🔒 Font size is locked!\nUnlock 'Lock Font Size' first to enter or refresh page count."] =
            "🔒 La taille de police est verrouillée !\nDéverrouillez d'abord la police pour saisir ou actualiser le nombre de pages.",
        ["Font Size Locked!\nPhysical page layout protected against accidental changes."] =
            "Taille de police verrouillée !\nLa mise en page physique est protégée contre les modifications accidentelles.",
        ["Font Size Unlocked.\nYou can now change font size or enter a new page count."] =
            "Taille de police déverrouillée.\nVous pouvez maintenant changer la police ou saisir un nouveau nombre de pages.",
        ["Fixed pages locked!\nRatio: %.2f taps per page.\nFont auto-locked."] =
            "Pages physiques synchronisées !\nRatio : %.2f écrans par page.\nPolice verrouillée automatiquement.",
        ["Module Disabled.\nReverted to original settings."] =
            "Module désactivé.\nRetour aux paramètres d'origine.",
        ["Module Enabled.\nPhysical page sync restored."] =
            "Module activé.\nSynchronisation des pages physiques restaurée.",
        ["Module Enabled.\nEnter physical page count to sync."] =
            "Module activé.\nSaisissez le nombre de pages physiques pour synchroniser.",
        ["All physical page settings for this book will be cleared and KOReader defaults restored.\n\nAre you sure?"] =
            "Tous les paramètres de pages physiques de ce livre seront effacés et les réglages par défaut restaurés.\n\nÊtes-vous sûr ?",
        ["Everything reset!"] = "Tout a été réinitialisé !",
        ["⚠️ Only available while reading a book."] = "⚠️ Disponible uniquement pendant la lecture.",
        ["Reading statistics enabled."] = "Statistiques de lecture activées.",
        ["Reading statistics disabled."] = "Statistiques de lecture désactivées.",
    },

    -- =========================================================================
    -- German (Deutsch)
    -- =========================================================================
    de = {
        ["⚙️ Physical Page Sync"] = "⚙️ Physische Seitensync",
        ["Physical Page Sync Settings"] = "Physische Seiteneinstellungen",
        ["Active"] = "Aktiv",
        ["Active (On / Off)"] = "Aktiv (Ein / Aus)",
        ["On"] = "Ein",
        ["Off"] = "Aus",
        ["Lock Font Size"] = "Schriftgröße sperren",
        ["🔒 Lock Font Size"] = "🔒 Schriftgröße sperren",
        ["Enter Page Count"] = "Seitenzahl eingeben",
        ["Enter Page Count (%d)"] = "Seitenzahl eingeben (%d)",
        ["Enter"] = "Eingeben",
        ["Reset Settings"] = "Zurücksetzen",
        ["Reset"] = "Zurücksetzen",
        ["Calculate & Save"] = "Berechnen & Speichern",
        ["Physical Page Count"] = "Physische Seitenzahl",
        ["Select Font Size"] = "Schriftgröße wählen",
        ["Save & Continue"] = "Speichern & Weiter",
        ["Cancel"] = "Abbrechen",
        ["Yes, Reset"] = "Ja, Zurücksetzen",
        ["Yes, Set Up"] = "Ja, Einrichten",
        ["Not Now"] = "Später",
        ["Don't Ask Again"] = "Nicht mehr fragen",
        ["Yes, Continue"] = "Ja, Weiter",
        ["No, Adjust Font"] = "Nein, Schrift wählen",
        ["Would you like to set up Physical Page Sync for this book?"] =
            "Möchtest du die physische Seitensynchronisierung für dieses Buch einrichten?",
        ["Have you set your preferred font size for this book?"] =
            "Hast du deine gewünschte Schriftgröße für dieses Buch bereits eingestellt?",
        ["Updating font size for physical page count. Please wait..."] =
            "Schriftgröße für physische Seitenzahl wird aktualisiert. Bitte warten...",
        ["Updating screen layout for physical page count. Please wait..."] =
            "Bildschirmlayout für physische Seitenzahl wird aktualisiert. Bitte warten...",
        ["Physical page ratio updated: %.2f screens/page"] =
            "Physisches Seitenverhältnis aktualisiert: %.2f Bildschirme/Seite",
        ["Physical Page Sync is only for reflowable books (EPUB, etc.), not PDF."] =
            "Physische Seitensynchronisierung ist nur für fließende Bücher (EPUB usw.), nicht für PDF.",
        ["Please set the module to 'Active' first."] =
            "Bitte aktiviere zuerst das Modul.",
        ["🔒 Font size locked! (Physical page sync active)\nUnlock Font Size to change."] =
            "🔒 Schriftgröße gesperrt! (Seitensync aktiv)\nZum Ändern zuerst entsperren.",
        ["🔒 Font size is locked!\nUnlock 'Lock Font Size' first to enter or refresh page count."] =
            "🔒 Schriftgröße ist gesperrt!\nEntsperre zuerst die Schriftgröße, um die Seitenzahl einzugeben.",
        ["Font Size Locked!\nPhysical page layout protected against accidental changes."] =
            "Schriftgröße gesperrt!\nPhysisches Seitenlayout vor versehentlichen Änderungen geschützt.",
        ["Font Size Unlocked.\nYou can now change font size or enter a new page count."] =
            "Schriftgröße entsperrt.\nDu kannst jetzt die Schriftgröße ändern oder eine neue Seitenzahl eingeben.",
        ["Fixed pages locked!\nRatio: %.2f taps per page.\nFont auto-locked."] =
            "Physische Seiten gesperrt!\nVerhältnis: %.2f Bildschirme pro Seite.\nSchrift automatisch gesperrt.",
        ["Module Disabled.\nReverted to original settings."] =
            "Modul deaktiviert.\nUrsprüngliche Einstellungen wiederhergestellt.",
        ["Module Enabled.\nPhysical page sync restored."] =
            "Modul aktiviert.\nPhysische Seitensynchronisierung wiederhergestellt.",
        ["Module Enabled.\nEnter physical page count to sync."] =
            "Modul aktiviert.\nGib die physische Seitenzahl zum Synchronisieren ein.",
        ["All physical page settings for this book will be cleared and KOReader defaults restored.\n\nAre you sure?"] =
            "Alle physischen Seiteneinstellungen für dieses Buch werden gelöscht und die Standardwerte wiederhergestellt.\n\nBist du sicher?",
        ["Everything reset!"] = "Alles zurückgesetzt!",
        ["⚠️ Only available while reading a book."] = "⚠️ Nur beim Lesen eines Buches verfügbar.",
        ["Reading statistics enabled."] = "Lesestatistik aktiviert.",
        ["Reading statistics disabled."] = "Lesestatistik deaktiviert.",
    },

    -- =========================================================================
    -- Portuguese (Português)
    -- =========================================================================
    pt = {
        ["⚙️ Physical Page Sync"] = "⚙️ Sincronizar Páginas Físicas",
        ["Physical Page Sync Settings"] = "Configurações de Páginas Físicas",
        ["Active"] = "Ativo",
        ["Active (On / Off)"] = "Ativo (Sim / Não)",
        ["On"] = "Sim",
        ["Off"] = "Não",
        ["Lock Font Size"] = "Bloquear Tamanho da Fonte",
        ["🔒 Lock Font Size"] = "🔒 Bloquear Tamanho da Fonte",
        ["Enter Page Count"] = "Inserir N.º de Páginas",
        ["Enter Page Count (%d)"] = "Inserir N.º de Páginas (%d)",
        ["Enter"] = "Inserir",
        ["Reset Settings"] = "Redefinir Ajustes",
        ["Reset"] = "Redefinir",
        ["Calculate & Save"] = "Calcular e Salvar",
        ["Physical Page Count"] = "Número de Páginas Físicas",
        ["Select Font Size"] = "Selecionar Tamanho da Fonte",
        ["Save & Continue"] = "Salvar e Continuar",
        ["Cancel"] = "Cancelar",
        ["Yes, Reset"] = "Sim, Redefinir",
        ["Yes, Set Up"] = "Sim, Configurar",
        ["Not Now"] = "Agora Não",
        ["Don't Ask Again"] = "Não Perguntar Novamente",
        ["Yes, Continue"] = "Sim, Continuar",
        ["No, Adjust Font"] = "Não, Ajustar Fonte",
        ["Would you like to set up Physical Page Sync for this book?"] =
            "Deseja configurar a sincronização de páginas físicas para este livro?",
        ["Have you set your preferred font size for this book?"] =
            "Você já definiu o tamanho de fonte preferido para este livro?",
        ["Updating font size for physical page count. Please wait..."] =
            "Atualizando tamanho da fonte para a contagem de páginas físicas. Aguarde...",
        ["Updating screen layout for physical page count. Please wait..."] =
            "Atualizando o layout da tela para a contagem de páginas físicas. Aguarde...",
        ["Physical page ratio updated: %.2f screens/page"] =
            "Proporção de páginas físicas atualizada: %.2f telas/página",
        ["Physical Page Sync is only for reflowable books (EPUB, etc.), not PDF."] =
            "A sincronização de páginas físicas é apenas para livros ajustáveis (EPUB, etc.), não PDF.",
        ["Please set the module to 'Active' first."] =
            "Ative o módulo primeiro.",
        ["🔒 Font size locked! (Physical page sync active)\nUnlock Font Size to change."] =
            "🔒 Tamanho da fonte bloqueado! (Sincronização ativa)\nDesbloqueie para alterar.",
        ["🔒 Font size is locked!\nUnlock 'Lock Font Size' first to enter or refresh page count."] =
            "🔒 O tamanho da fonte está bloqueado!\nDesbloqueie primeiro para inserir ou atualizar o número de páginas.",
        ["Font Size Locked!\nPhysical page layout protected against accidental changes."] =
            "Tamanho da fonte bloqueado!\nLayout de páginas físicas protegido contra alterações acidentais.",
        ["Font Size Unlocked.\nYou can now change font size or enter a new page count."] =
            "Tamanho da fonte desbloqueado.\nAgora você pode alterar a fonte ou inserir um novo número de páginas.",
        ["Fixed pages locked!\nRatio: %.2f taps per page.\nFont auto-locked."] =
            "Páginas físicas sincronizadas!\nProporção: %.2f telas por página.\nFonte bloqueada automaticamente.",
        ["Module Disabled.\nReverted to original settings."] =
            "Módulo desativado.\nConfigurações originais restauradas.",
        ["Module Enabled.\nPhysical page sync restored."] =
            "Módulo ativado.\nSincronização de páginas físicas restaurada.",
        ["Module Enabled.\nEnter physical page count to sync."] =
            "Módulo ativado.\nInsira o número de páginas físicas para sincronizar.",
        ["All physical page settings for this book will be cleared and KOReader defaults restored.\n\nAre you sure?"] =
            "Todas as configurações de páginas físicas deste livro serão apagadas e os padrões restaurados.\n\nTem certeza?",
        ["Everything reset!"] = "Tudo redefinido!",
        ["⚠️ Only available while reading a book."] = "⚠️ Disponível apenas durante a leitura.",
        ["Reading statistics enabled."] = "Estatísticas de leitura ativadas.",
        ["Reading statistics disabled."] = "Estatísticas de leitura desativadas.",
    },

    -- =========================================================================
    -- Italian (Italiano)
    -- =========================================================================
    it = {
        ["⚙️ Physical Page Sync"] = "⚙️ Sincronizza Pagine Fisiche",
        ["Physical Page Sync Settings"] = "Impostazioni Pagine Fisiche",
        ["Active"] = "Attivo",
        ["Active (On / Off)"] = "Attivo (Sì / No)",
        ["On"] = "Sì",
        ["Off"] = "No",
        ["Lock Font Size"] = "Blocca Dimensione Carattere",
        ["🔒 Lock Font Size"] = "🔒 Blocca Dimensione Carattere",
        ["Enter Page Count"] = "Inserisci N.º Pagine",
        ["Enter Page Count (%d)"] = "Inserisci N.º Pagine (%d)",
        ["Enter"] = "Inserisci",
        ["Reset Settings"] = "Ripristina Impostazioni",
        ["Reset"] = "Ripristina",
        ["Calculate & Save"] = "Calcola e Salva",
        ["Physical Page Count"] = "Numero di Pagine Fisiche",
        ["Select Font Size"] = "Seleziona Dimensione Carattere",
        ["Save & Continue"] = "Salva e Continua",
        ["Cancel"] = "Annulla",
        ["Yes, Reset"] = "Sì, Ripristina",
        ["Yes, Set Up"] = "Sì, Configura",
        ["Not Now"] = "Non Ora",
        ["Don't Ask Again"] = "Non Chiedere Più",
        ["Yes, Continue"] = "Sì, Continua",
        ["No, Adjust Font"] = "No, Scegli Carattere",
        ["Would you like to set up Physical Page Sync for this book?"] =
            "Vuoi configurare la sincronizzazione delle pagine fisiche per questo libro?",
        ["Have you set your preferred font size for this book?"] =
            "Hai già impostato la dimensione del carattere preferita per questo libro?",
        ["Updating font size for physical page count. Please wait..."] =
            "Aggiornamento dimensione carattere per il conteggio pagine fisiche. Attendere...",
        ["Updating screen layout for physical page count. Please wait..."] =
            "Aggiornamento del layout dello schermo per il conteggio pagine fisiche. Attendere...",
        ["Physical page ratio updated: %.2f screens/page"] =
            "Rapporto pagine fisiche aggiornato: %.2f schermate/pagina",
        ["Physical Page Sync is only for reflowable books (EPUB, etc.), not PDF."] =
            "La sincronizzazione delle pagine fisiche è solo per libri adattabili (EPUB, ecc.), non PDF.",
        ["Please set the module to 'Active' first."] =
            "Attiva prima il modulo.",
        ["🔒 Font size locked! (Physical page sync active)\nUnlock Font Size to change."] =
            "🔒 Dimensione carattere bloccata! (Sincronizzazione attiva)\nSbloccala per modificarla.",
        ["🔒 Font size is locked!\nUnlock 'Lock Font Size' first to enter or refresh page count."] =
            "🔒 La dimensione del carattere è bloccata!\nSbloccala prima per inserire o aggiornare il numero di pagine.",
        ["Font Size Locked!\nPhysical page layout protected against accidental changes."] =
            "Dimensione carattere bloccata!\nLayout delle pagine fisiche protetto da modifiche accidentali.",
        ["Font Size Unlocked.\nYou can now change font size or enter a new page count."] =
            "Dimensione carattere sbloccata.\nOra puoi cambiare carattere o inserire un nuovo numero di pagine.",
        ["Fixed pages locked!\nRatio: %.2f taps per page.\nFont auto-locked."] =
            "Pagine fisiche sincronizzate!\nRapporto: %.2f schermate per pagina.\nCarattere bloccato automaticamente.",
        ["Module Disabled.\nReverted to original settings."] =
            "Modulo disattivato.\nImpostazioni originali ripristinate.",
        ["Module Enabled.\nPhysical page sync restored."] =
            "Modulo attivato.\nSincronizzazione pagine fisiche ripristinata.",
        ["Module Enabled.\nEnter physical page count to sync."] =
            "Modulo attivato.\nInserisci il numero di pagine fisiche per sincronizzare.",
        ["All physical page settings for this book will be cleared and KOReader defaults restored.\n\nAre you sure?"] =
            "Tutte le impostazioni delle pagine fisiche per questo libro verranno eliminate e ripristinate ai valori predefiniti.\n\nSei sicuro?",
        ["Everything reset!"] = "Tutto ripristinato!",
        ["⚠️ Only available while reading a book."] = "⚠️ Disponibile solo durante la lettura.",
        ["Reading statistics enabled."] = "Statistiche di lettura attivate.",
        ["Reading statistics disabled."] = "Statistiche di lettura disattivate.",
    },

    -- =========================================================================
    -- Polish (Polski)
    -- =========================================================================
    pl = {
        ["⚙️ Physical Page Sync"] = "⚙️ Synchronizacja Stron Fizycznych",
        ["Physical Page Sync Settings"] = "Ustawienia Stron Fizycznych",
        ["Active"] = "Aktywne",
        ["Active (On / Off)"] = "Aktywne (Wł. / Wył.)",
        ["On"] = "Wł.",
        ["Off"] = "Wył.",
        ["Lock Font Size"] = "Zablokuj Rozmiar Czcionki",
        ["🔒 Lock Font Size"] = "🔒 Zablokuj Rozmiar Czcionki",
        ["Enter Page Count"] = "Wpisz Liczbę Stron",
        ["Enter Page Count (%d)"] = "Wpisz Liczbę Stron (%d)",
        ["Enter"] = "Wpisz",
        ["Reset Settings"] = "Resetuj Ustawienia",
        ["Reset"] = "Resetuj",
        ["Calculate & Save"] = "Oblicz i Zapisz",
        ["Physical Page Count"] = "Liczba Stron Fizycznych",
        ["Select Font Size"] = "Wybierz Rozmiar Czcionki",
        ["Save & Continue"] = "Zapisz i Kontynuuj",
        ["Cancel"] = "Anuluj",
        ["Yes, Reset"] = "Tak, Resetuj",
        ["Yes, Set Up"] = "Tak, Skonfiguruj",
        ["Not Now"] = "Nie Teraz",
        ["Don't Ask Again"] = "Nie Pytaj Ponownie",
        ["Yes, Continue"] = "Tak, Kontynuuj",
        ["No, Adjust Font"] = "Nie, Zmień Czcionkę",
        ["Would you like to set up Physical Page Sync for this book?"] =
            "Czy chcesz skonfigurować synchronizację stron fizycznych dla tej książki?",
        ["Have you set your preferred font size for this book?"] =
            "Czy ustawiłeś już preferowany rozmiar czcionki dla tej książki?",
        ["Updating font size for physical page count. Please wait..."] =
            "Aktualizowanie rozmiaru czcionki dla liczby stron fizycznych. Proszę czekać...",
        ["Updating screen layout for physical page count. Please wait..."] =
            "Aktualizowanie układu ekranu dla liczby stron fizycznych. Proszę czekać...",
        ["Physical page ratio updated: %.2f screens/page"] =
            "Zaktualizowano proporcję stron fizycznych: %.2f ekranów/stronę",
        ["Physical Page Sync is only for reflowable books (EPUB, etc.), not PDF."] =
            "Synchronizacja stron fizycznych działa tylko dla książek z płynnym tekstem (EPUB itp.), nie dla PDF.",
        ["Please set the module to 'Active' first."] =
            "Najpierw ustaw moduł jako 'Aktywne'.",
        ["🔒 Font size locked! (Physical page sync active)\nUnlock Font Size to change."] =
            "🔒 Rozmiar czcionki zablokowany! (Synchronizacja aktywna)\nOdblokuj, aby zmienić.",
        ["🔒 Font size is locked!\nUnlock 'Lock Font Size' first to enter or refresh page count."] =
            "🔒 Rozmiar czcionki jest zablokowany!\nOdblokuj najpierw czcionkę, aby wpisać lub odświeżyć liczbę stron.",
        ["Font Size Locked!\nPhysical page layout protected against accidental changes."] =
            "Rozmiar czcionki zablokowany!\nUkład stron fizycznych jest chroniony przed przypadkową zmianą.",
        ["Font Size Unlocked.\nYou can now change font size or enter a new page count."] =
            "Rozmiar czcionki odblokowany.\nMożesz teraz zmienić czcionkę lub wpisać nową liczbę stron.",
        ["Fixed pages locked!\nRatio: %.2f taps per page.\nFont auto-locked."] =
            "Strony fizyczne zsynchronizowane!\nProporcja: %.2f ekranów na stronę.\nCzcionka automatycznie zablokowana.",
        ["Module Disabled.\nReverted to original settings."] =
            "Moduł wyłączony.\nPrzywrócono oryginalne ustawienia.",
        ["Module Enabled.\nPhysical page sync restored."] =
            "Moduł włączony.\nPrzywrócono synchronizację stron fizycznych.",
        ["Module Enabled.\nEnter physical page count to sync."] =
            "Moduł włączony.\nWpisz liczbę stron fizycznych, aby zsynchronizować.",
        ["All physical page settings for this book will be cleared and KOReader defaults restored.\n\nAre you sure?"] =
            "Wszystkie ustawienia stron fizycznych dla tej książki zostaną usunięte i przywrócone domyślne.\n\nCzy na pewno?",
        ["Everything reset!"] = "Wszystko zresetowano!",
        ["⚠️ Only available while reading a book."] = "⚠️ Dostępne tylko podczas czytania książki.",
        ["Reading statistics enabled."] = "Statystyki czytania włączone.",
        ["Reading statistics disabled."] = "Statystyki czytania wyłączone.",
    },

    -- =========================================================================
    -- Dutch (Nederlands)
    -- =========================================================================
    nl = {
        ["⚙️ Physical Page Sync"] = "⚙️ Fysieke Paginasync",
        ["Physical Page Sync Settings"] = "Instellingen Fysieke Pagina's",
        ["Active"] = "Actief",
        ["Active (On / Off)"] = "Actief (Aan / Uit)",
        ["On"] = "Aan",
        ["Off"] = "Uit",
        ["Lock Font Size"] = "Lettergrootte vergrendelen",
        ["🔒 Lock Font Size"] = "🔒 Lettergrootte vergrendelen",
        ["Enter Page Count"] = "Aantal pagina's invoeren",
        ["Enter Page Count (%d)"] = "Aantal pagina's invoeren (%d)",
        ["Enter"] = "Invoeren",
        ["Reset Settings"] = "Instellingen resetten",
        ["Reset"] = "Resetten",
        ["Calculate & Save"] = "Berekenen en opslaan",
        ["Physical Page Count"] = "Aantal fysieke pagina's",
        ["Select Font Size"] = "Lettergrootte kiezen",
        ["Save & Continue"] = "Opslaan en doorgaan",
        ["Cancel"] = "Annuleren",
        ["Yes, Reset"] = "Ja, resetten",
        ["Yes, Set Up"] = "Ja, instellen",
        ["Not Now"] = "Niet nu",
        ["Don't Ask Again"] = "Niet meer vragen",
        ["Yes, Continue"] = "Ja, doorgaan",
        ["No, Adjust Font"] = "Nee, lettertype aanpassen",
        ["Would you like to set up Physical Page Sync for this book?"] =
            "Wil je fysieke paginasynchronisatie instellen voor dit boek?",
        ["Have you set your preferred font size for this book?"] =
            "Heb je je gewenste lettergrootte voor dit boek al ingesteld?",
        ["Updating font size for physical page count. Please wait..."] =
            "Lettergrootte wordt bijgewerkt voor fysiek pagina-aantal. Even geduld...",
        ["Updating screen layout for physical page count. Please wait..."] =
            "Schermindeling wordt bijgewerkt voor fysiek pagina-aantal. Even geduld...",
        ["Physical page ratio updated: %.2f screens/page"] =
            "Fysieke paginaverhouding bijgewerkt: %.2f schermen/pagina",
        ["Physical Page Sync is only for reflowable books (EPUB, etc.), not PDF."] =
            "Fysieke paginasynchronisatie is alleen voor aanpasbare boeken (EPUB, enz.), niet voor PDF.",
        ["Please set the module to 'Active' first."] =
            "Zet de module eerst op 'Actief'.",
        ["🔒 Font size locked! (Physical page sync active)\nUnlock Font Size to change."] =
            "🔒 Lettergrootte vergrendeld! (Paginasync actief)\nOntgrendel eerst om te wijzigen.",
        ["🔒 Font size is locked!\nUnlock 'Lock Font Size' first to enter or refresh page count."] =
            "🔒 Lettergrootte is vergrendeld!\nOntgrendel eerst de lettergrootte om het aantal pagina's te wijzigen.",
        ["Font Size Locked!\nPhysical page layout protected against accidental changes."] =
            "Lettergrootte vergrendeld!\nFysieke pagina-indeling beschermd tegen onbedoelde wijzigingen.",
        ["Font Size Unlocked.\nYou can now change font size or enter a new page count."] =
            "Lettergrootte ontgrendeld.\nJe kunt nu de lettergrootte wijzigen of een nieuw aantal pagina's invoeren.",
        ["Fixed pages locked!\nRatio: %.2f taps per page.\nFont auto-locked."] =
            "Fysieke pagina's gesynchroniseerd!\nVerhouding: %.2f schermen per pagina.\nLettergrootte automatisch vergrendeld.",
        ["Module Disabled.\nReverted to original settings."] =
            "Module uitgeschakeld.\nOorspronkelijke instellingen hersteld.",
        ["Module Enabled.\nPhysical page sync restored."] =
            "Module ingeschakeld.\nFysieke paginasynchronisatie hersteld.",
        ["Module Enabled.\nEnter physical page count to sync."] =
            "Module ingeschakeld.\nVoer het aantal fysieke pagina's in om te synchroniseren.",
        ["All physical page settings for this book will be cleared and KOReader defaults restored.\n\nAre you sure?"] =
            "Alle fysieke pagina-instellingen voor dit boek worden gewist en de standaardinstellingen hersteld.\n\nWeet je het zeker?",
        ["Everything reset!"] = "Alles gereset!",
        ["⚠️ Only available while reading a book."] = "⚠️ Alleen beschikbaar tijdens het lezen.",
        ["Reading statistics enabled."] = "Leesstatistieken ingeschakeld.",
        ["Reading statistics disabled."] = "Leesstatistieken uitgeschakeld.",
    },
}

local function getActiveLangCode()
    local lang = GetText.current_lang
    if not lang or lang == "C" then
        if _G.G_reader_settings and _G.G_reader_settings.readSetting then
            lang = _G.G_reader_settings:readSetting("language")
        end
    end
    if type(lang) == "string" and #lang >= 2 then
        return string.lower(string.sub(lang, 1, 2))
    end
    return nil
end

local mt = getmetatable(GetText)
if mt and not mt._pps_lang_pack_patched then
    mt._pps_lang_pack_patched = true
    local orig_call = mt.__call

    mt.__call = function(self_gt, msgid)
        local code = getActiveLangCode()
        local dict = code and LANG_DICTS[code]
        if dict and dict[msgid] then
            return dict[msgid]
        end
        return orig_call(self_gt, msgid)
    end
end

logger.info("PhysicalPageSync: Multi-language pack (tr/es/fr/de/pt/it/pl/nl) initialized.")
