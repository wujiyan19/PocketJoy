import { PageDestination } from '../../components/PageDestination';
import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { SemanticColors, FontTokens, SpacingTokens, RadiusTokens } from '../../common/DesignTokens';
import { GameDifficulty, getDifficultyLabel } from '../../common/GameConstants';
import { BackupImportResult, GameDataManager } from '../../model/GameData';
import { AppTheme } from '../../common/AppTheme';
import { AppInfo } from '../../common/AppInfo';
import { Haptics } from '../../common/Haptics';
import { SafeAreaInsets, SafeAreaState } from '../../common/SafeAreaInsets';
import { SettingsHeader } from '../../components/SettingsHeader';
import { SettingsChoice } from '../../components/SettingsChoice';
import { SettingsSwitchRow } from '../../components/SettingsSwitchRow';
import { GameSound, gameSound } from '../../common/GameSound';
import { SettingsVolumeRow } from '../../components/SettingsVolumeRow';
import { GameCards } from '../../widgets/GameCardData';

@ComponentV2
export struct SettingsPage {
  @Local safeArea: SafeAreaState = SafeAreaInsets.state;
  @Param pathStack: NavPathStack = new NavPathStack();
  @Param onDataChanged: () => void = () => {};
  @Local themeMode: string = GameDataManager.getThemeMode();
  @Local difficulty: GameDifficulty = GameDataManager.getDefaultDifficulty();
  @Local hapticsEnabled: boolean = GameDataManager.getSetting('hapticsEnabled', true);
  @Local sound: GameSound = gameSound;
  @Local rememberDifficulty: boolean = GameDataManager.getSetting('rememberDifficulty', false);
  @Local confirmExitEnabled: boolean = GameDataManager.getSetting('confirmExitEnabled', true);
  @Local version: string = AppInfo.version();
  @Local backupSheetOpen: boolean = false;
  @Local backupText: string = '';

  openBackupSheet(): void {
    this.backupSheetOpen = true;
  }

  async exportBackupToFile(): Promise<void> {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const json: string = GameDataManager.exportBackupJson(true);
      const options: picker.DocumentSaveOptions = new picker.DocumentSaveOptions();
      options.newFileNames = ['pocketjoy-backup.json'];
      options.fileSuffixChoices = ['.json'];
      const docPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(context);
      const uris: string[] = await docPicker.save(options);
      if (uris.length === 0) { return; }
      const encoder: util.TextEncoder = new util.TextEncoder();
      const bytes: Uint8Array = encoder.encodeInto(json);
      const file: fileIo.File = fileIo.openSync(uris[0],
        fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
      try {
        const sliced: ArrayBuffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
        fileIo.writeSync(file.fd, sliced);
      } finally {
        fileIo.closeSync(file.fd);
      }
      this.showMessage($r('app.string.settings_backup_export_done'));
    } catch (e) {
      hilog.error(0x0000, 'LittleGames', 'Failed to export backup file');
      this.showMessage($r('app.string.settings_backup_export_failed'));
    }
  }

  async importBackupFromFile(): Promise<void> {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const options: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = ['.json'];
      const docPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(context);
      const uris: string[] = await docPicker.select(options);
      if (uris.length === 0) { return; }
      const file: fileIo.File = fileIo.openSync(uris[0], fileIo.OpenMode.READ_ONLY);
      let text: string = '';
      try {
        const stat: fileIo.Stat = fileIo.statSync(file.fd);
        if (stat.size <= 0 || stat.size > 524288) {
          this.showMessage($r('app.string.settings_backup_import_invalid'));
          return;
        }
        const buf: ArrayBuffer = new ArrayBuffer(stat.size);
        fileIo.readSync(file.fd, buf);
        const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
        text = decoder.decodeToString(new Uint8Array(buf));
      } finally {
        fileIo.closeSync(file.fd);
      }
      this.confirmImportBackup(text);
    } catch (e) {
      hilog.error(0x0000, 'LittleGames', 'Failed to import backup file');
      this.showMessage($r('app.string.settings_backup_import_invalid'));
    }
  }

  confirmImportBackup(raw: string): void {
    this.getUIContext().showAlertDialog({
      title: $r('app.string.settings_backup_import_confirm_title'),
      message: $r('app.string.settings_backup_import_confirm_desc'),
      autoCancel: false,
      primaryButton: { value: $r('app.string.settings_cancel'), action: () => {} },
      secondaryButton: { value: $r('app.string.settings_backup_import_action'), action: () => {
        this.applyBackupImport(raw);
      } }
    });
  }

  applyBackupImport(raw: string): void {
    const res: BackupImportResult = GameDataManager.importBackupJson(raw);
    if (!res.ok) {
      this.showMessage($r('app.string.settings_backup_import_invalid'));
      return;
    }
    this.themeMode = GameDataManager.getThemeMode();
    this.difficulty = GameDataManager.getDefaultDifficulty();
    this.hapticsEnabled = GameDataManager.getSetting('hapticsEnabled', true);
    this.rememberDifficulty = GameDataManager.getSetting('rememberDifficulty', false);
    this.confirmExitEnabled = GameDataManager.getSetting('confirmExitEnabled', true);
    this.applyTheme(this.themeMode);
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (context) { GameCards.publish(context); }
    this.onDataChanged();
    this.backupSheetOpen = false;
    this.showMessage($r('app.string.settings_backup_import_done'));
  }

  @Builder
  BackupSheet() {
    Column({ space: SpacingTokens.md }) {
      Row({ space: SpacingTokens.md }) {
        Text($r('app.string.settings_backup')).fontFamily(FontTokens.family)
          .fontSize(FontTokens.sizeTitle).fontWeight(FontTokens.weightBold)
          .fontColor(SemanticColors.textPrimary).layoutWeight(1)
        Button() { SymbolGlyph($r('sys.symbol.xmark')).fontSize(18).fontColor([SemanticColors.textSecondary]) }
          .type(ButtonType.Circle).width(40).height(40).backgroundColor(SemanticColors.surfaceHover)
          .onClick(() => { this.backupSheetOpen = false; })
      }.width('100%')
      Text($r('app.string.settings_backup_sheet_desc')).fontFamily(FontTokens.family)
        .fontSize(FontTokens.sizeBodySmall).fontColor(SemanticColors.textSecondary).width('100%')
      Row({ space: SpacingTokens.sm }) {
        Button($r('app.string.settings_backup_export_file'), { type: ButtonType.Normal })
          .layoutWeight(1).height(44).borderRadius(RadiusTokens.md)
          .backgroundColor(SemanticColors.primary).fontColor(SemanticColors.textOnPrimary)
          .id('backup-export-file')
          .onClick(() => { this.exportBackupToFile(); })
        Button($r('app.string.settings_backup_import_file'), { type: ButtonType.Normal })
          .layoutWeight(1).height(44).borderRadius(RadiusTokens.md)
          .backgroundColor(SemanticColors.surfaceHover).fontColor(SemanticColors.textPrimary)
          .id('backup-import-file')
          .onClick(() => { this.importBackupFromFile(); })
      }.width('100%')
      TextArea({ text: this.backupText, placeholder: $r('app.string.settings_backup_placeholder') })
        .height(160).width('100%').backgroundColor(SemanticColors.surfaceHover)
        .borderRadius(RadiusTokens.md).fontSize(FontTokens.sizeCaption)
        .id('backup-json-input')
        .onChange((val: string) => { this.backupText = val; })
      Row({ space: SpacingTokens.sm }) {
        Button($r('app.string.settings_backup_generate_text'), { type: ButtonType.Normal })
          .layoutWeight(1).height(44).borderRadius(RadiusTokens.md)
          .backgroundColor(SemanticColors.surfaceHover).fontColor(SemanticColors.textPrimary)
          .id('backup-generate-text')
          .onClick(() => {
            this.backupText = GameDataManager.exportBackupJson(true);
            this.showMessage($r('app.string.settings_backup_text_ready'));
          })
        Button($r('app.string.settings_backup_import_text'), { type: ButtonType.Normal })
          .layoutWeight(1).height(44).borderRadius(RadiusTokens.md)
          .backgroundColor(SemanticColors.primary).fontColor(SemanticColors.textOnPrimary)
          .enabled(this.backupText.trim().length > 0)
          .id('backup-import-text')
          .onClick(() => { this.confirmImportBackup(this.backupText.trim()); })
      }.width('100%')
    }.width('100%').padding({ left: SpacingTokens.base, right: SpacingTokens.base, top: SpacingTokens.md, bottom: SpacingTokens.xl + this.safeArea.bottom })
  }

  applyTheme(mode: string): boolean {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    if (AppTheme.apply(context, mode)) { return true; }
    this.showMessage($r('app.string.settings_theme_failed'));
    return false;
  }

  showMessage(message: Resource): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message });
    } catch (e) {
      hilog.error(0x0000, 'LittleGames', 'Failed to show settings feedback');
    }
  }

  changeTheme(mode: string): void {
    if (this.themeMode === mode || !this.applyTheme(mode)) { return; }
    GameDataManager.setTextSetting('themeMode', mode);
    this.themeMode = mode;
  }

  changeDifficulty(value: GameDifficulty): void {
    this.difficulty = value;
    GameDataManager.setTextSetting('defaultDifficulty', value);
  }

  confirmReset(): void {
    this.getUIContext().showAlertDialog({
      title: $r('app.string.settings_reset'),
      message: $r('app.string.settings_reset_confirm'),
      autoCancel: false,
      primaryButton: { value: $r('app.string.settings_cancel'), action: () => {} },
      secondaryButton: { value: $r('app.string.settings_restore'), action: () => {
        if (!this.applyTheme('system')) { return; }
        GameDataManager.resetSettings();
        this.themeMode = GameDataManager.getThemeMode();
        this.difficulty = GameDataManager.getDefaultDifficulty();
        this.hapticsEnabled = GameDataManager.getSetting('hapticsEnabled', true);
        this.rememberDifficulty = GameDataManager.getSetting('rememberDifficulty', false);
        this.confirmExitEnabled = GameDataManager.getSetting('confirmExitEnabled', true);
        this.showMessage($r('app.string.settings_reset_done'));
      } }
    });
  }

  confirmClear(): void {
    this.getUIContext().showAlertDialog({
      title: $r('app.string.settings_clear'),
      message: $r('app.string.settings_clear_confirm'),
      autoCancel: false,
      primaryButton: { value: $r('app.string.settings_cancel'), action: () => {} },
      secondaryButton: { value: $r('app.string.settings_clear_action'), fontColor: SemanticColors.errorText, action: () => {
        GameDataManager.clearPlayData();
        const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
        if (context) { GameCards.publish(context); }
        this.onDataChanged();
        this.showMessage($r('app.string.settings_clear_done'));
      } }
    });
  }

  @Builder
  SectionTitle(title: Resource) {
    Text(title)
      .fontFamily(FontTokens.family).fontSize(FontTokens.sizeBody)
      .fontWeight(FontTokens.weightMedium).fontColor(SemanticColors.textSecondary)
      .width('100%').textAlign(TextAlign.Start)
      .padding({ left: SpacingTokens.base, top: SpacingTokens.xl, bottom: SpacingTokens.md })
  }

  @Builder
  GroupDivider() {
    Row() {
      Row().height($r('app.float.home_group_divider_height')).layoutWeight(1)
        .backgroundColor(SemanticColors.divider)
    }.width('100%').padding({ left: SpacingTokens.base, right: SpacingTokens.base })
  }

  @Builder
  Description(title: Resource, detail: Resource) {
    Column({ space: SpacingTokens.xs }) {
      Text(title).fontFamily(FontTokens.family).fontSize(FontTokens.sizeBodyLarge)
        .fontWeight(FontTokens.weightMedium).fontColor(SemanticColors.textPrimary)
      Text(detail).fontFamily(FontTokens.family).fontSize(FontTokens.sizeBody)
        .fontColor(SemanticColors.textSecondary)
    }.alignItems(HorizontalAlign.Start).layoutWeight(1)
  }

  @Builder
  LinkRow(title: Resource, detail: Resource | string, action: () => void, destructive: boolean = false) {
    Button() {
      Row({ space: SpacingTokens.md }) {
        Column({ space: SpacingTokens.xs }) {
          Text(title).fontFamily(FontTokens.family).fontSize(FontTokens.sizeBodyLarge)
            .fontWeight(FontTokens.weightMedium)
            .fontColor(destructive ? SemanticColors.errorText : SemanticColors.textPrimary)
          Text(detail).fontFamily(FontTokens.family).fontSize(FontTokens.sizeBody)
            .fontColor(SemanticColors.textSecondary)
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor([SemanticColors.textTertiary])
      }.width('100%')
    }.type(ButtonType.Normal).width('100%')
    .constraintSize({ minHeight: $r('app.float.home_settings_row_min_height') })
    .padding(SpacingTokens.base).backgroundColor(SemanticColors.surface)
    .onClick(action)
  }

  @Builder
  PageHeader() {
    SettingsHeader({ onBack: () => { this.pathStack.pop(); } })
  }

  @Builder
  PageContent() {
    Column() {

      Scroll() {
        Column() {
          Text($r('app.string.settings_intro')).fontFamily(FontTokens.family)
            .fontSize(FontTokens.sizeBody).fontColor(SemanticColors.textSecondary)
            .width('100%').textAlign(TextAlign.Start).padding({ left: SpacingTokens.base })

          this.SectionTitle($r('app.string.settings_appearance'))
          Column({ space: SpacingTokens.md }) {
            Row() { this.Description($r('app.string.settings_theme'), $r('app.string.settings_theme_desc')) }
            Row({ space: SpacingTokens.sm }) {
              SettingsChoice({ label: $r('app.string.settings_theme_system'), selected: this.themeMode === 'system', onChoose: () => { this.changeTheme('system'); } })
              SettingsChoice({ label: $r('app.string.settings_theme_light'), selected: this.themeMode === 'light', onChoose: () => { this.changeTheme('light'); } })
              SettingsChoice({ label: $r('app.string.settings_theme_dark'), selected: this.themeMode === 'dark', onChoose: () => { this.changeTheme('dark'); } })
            }.width('100%')
          }.width('100%').padding(SpacingTokens.base).backgroundColor(SemanticColors.surface).borderRadius(RadiusTokens.lg)

          this.SectionTitle($r('app.string.settings_gameplay'))
          Column() {
            Column({ space: SpacingTokens.md }) {
              Row() { this.Description($r('app.string.settings_difficulty'), $r('app.string.settings_difficulty_desc')) }
              Row({ space: SpacingTokens.sm }) {
                SettingsChoice({ label: getDifficultyLabel(GameDifficulty.EASY), selected: this.difficulty === GameDifficulty.EASY, onChoose: () => { this.changeDifficulty(GameDifficulty.EASY); } })
                SettingsChoice({ label: getDifficultyLabel(GameDifficulty.NORMAL), selected: this.difficulty === GameDifficulty.NORMAL, onChoose: () => { this.changeDifficulty(GameDifficulty.NORMAL); } })
                SettingsChoice({ label: getDifficultyLabel(GameDifficulty.HARD), selected: this.difficulty === GameDifficulty.HARD, onChoose: () => { this.changeDifficulty(GameDifficulty.HARD); } })
              }.width('100%')
            }.width('100%').padding(SpacingTokens.base)
            this.GroupDivider()
            SettingsSwitchRow({ title: $r('app.string.settings_remember_difficulty'), detail: $r('app.string.settings_remember_difficulty_desc'), isOn: this.rememberDifficulty, onToggle: (value: boolean) => {
              this.rememberDifficulty = value;
              GameDataManager.setSetting('rememberDifficulty', value);
            } })
            this.GroupDivider()
            SettingsSwitchRow({ title: $r('app.string.settings_sound'), detail: $r('app.string.settings_sound_desc'), isOn: this.sound.enabled, onToggle: (value: boolean) => {
              GameDataManager.setSetting('soundEnabled', value);
            } })
            this.GroupDivider()
            SettingsVolumeRow()
            this.GroupDivider()
            SettingsSwitchRow({ title: $r('app.string.settings_haptics'), detail: $r('app.string.settings_haptics_desc'), isOn: this.hapticsEnabled, onToggle: (value: boolean) => {
              this.hapticsEnabled = value;
              GameDataManager.setSetting('hapticsEnabled', value);
              if (value) { Haptics.success(); }
            } })
            this.GroupDivider()
            SettingsSwitchRow({ title: $r('app.string.settings_confirm_exit'), detail: $r('app.string.settings_confirm_exit_desc'), isOn: this.confirmExitEnabled, onToggle: (value: boolean) => {
              this.confirmExitEnabled = value;
              GameDataManager.setSetting('confirmExitEnabled', value);
            } })
          }.width('100%').backgroundColor(SemanticColors.surface).borderRadius(RadiusTokens.lg)

          this.SectionTitle($r('app.string.settings_data'))
          Column() {
            this.LinkRow($r('app.string.settings_backup'), $r('app.string.settings_backup_desc'), () => { this.openBackupSheet(); })
            this.GroupDivider()
            this.LinkRow($r('app.string.settings_reset'), $r('app.string.settings_reset_desc'), () => { this.confirmReset(); })
            this.GroupDivider()
            this.LinkRow($r('app.string.settings_clear'), $r('app.string.settings_clear_desc'), () => { this.confirmClear(); }, true)
          }.width('100%').backgroundColor(SemanticColors.surface).borderRadius(RadiusTokens.lg).clip(true)
            .bindSheet($$this.backupSheetOpen, this.BackupSheet, {
              height: SheetSize.FIT_CONTENT, preferType: SheetType.BOTTOM, showClose: false, dragBar: true,
              backgroundColor: SemanticColors.surface, onDisappear: () => { this.backupSheetOpen = false; }
            })

          this.SectionTitle($r('app.string.settings_about_section'))
          Column() {
            this.LinkRow($r('app.string.settings_about'), $r('app.string.settings_about_desc'), () => {
              this.pathStack.pushPathByName('AboutPage', null);
            })
          }.width('100%').backgroundColor(SemanticColors.surface).borderRadius(RadiusTokens.lg).clip(true)
          Row({ space: SpacingTokens.md }) {
            Text($r('app.string.settings_version')).fontFamily(FontTokens.family)
              .fontSize(FontTokens.sizeCaption).fontColor(SemanticColors.textTertiary).layoutWeight(1)
            Text(this.version.length > 0 ? this.version : $r('app.string.settings_version_unavailable'))
              .fontFamily(FontTokens.family).fontSize(FontTokens.sizeBodySmall).fontColor(SemanticColors.textTertiary)
          }.width('100%').padding(SpacingTokens.base)
        }.width('100%').constraintSize({ maxWidth: $r('app.float.home_detail_max_width') })
        .padding({ left: SpacingTokens.pageHorizontal, right: SpacingTokens.pageHorizontal,
          bottom: SpacingTokens.xxl + this.safeArea.bottom })
      }.layoutWeight(1).width('100%').align(Alignment.Top)
        .scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
    }.width('100%').height('100%').backgroundColor(SemanticColors.bg)
  }

  build() {
    PageDestination({ gameId: '', header: () => { this.PageHeader(); }, content: () => { this.PageContent(); } })
  }
}
