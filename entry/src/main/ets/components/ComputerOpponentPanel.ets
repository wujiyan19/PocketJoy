import { SemanticColors, FontTokens, SpacingTokens, RadiusTokens } from '../common/DesignTokens';
import { GameDifficulty, getDifficultyLabel } from '../common/GameConstants';

@ComponentV2
export struct ComputerOpponentPanel {
  @Param gameId: string = '';
  @Param thinking: boolean = false;
  @Param player: number = 2;
  @Param difficulty: GameDifficulty = GameDifficulty.NORMAL;
  @Param playAsBlack: boolean = false;
  @Param onToggleSide: (playAsBlack: boolean) => void = () => {};

  description(): Resource {
    if (this.gameId === 'xiangqi') { return $r('app.string.computer_xiangqi'); }
    return $r('app.string.computer_chess');
  }

  firstSideLabel(): Resource {
    return this.gameId === 'xiangqi' ? $r('app.string.chess_side_first_xiangqi') : $r('app.string.chess_side_first_chess');
  }

  build() {
    Column({ space: SpacingTokens.sm }) {
      Row({ space: SpacingTokens.sm }) {
        Text($r('app.string.computer_mode')).fontFamily(FontTokens.family).fontSize(FontTokens.sizeBody)
          .fontWeight(FontTokens.weightSemibold).fontColor(SemanticColors.textPrimary).layoutWeight(1)
        Text(getDifficultyLabel(this.difficulty)).fontFamily(FontTokens.family).fontSize(FontTokens.sizeCaption)
          .fontColor(SemanticColors.textSecondary)
      }.width('100%')
      Text(this.description()).fontFamily(FontTokens.family).fontSize(FontTokens.sizeCaption)
        .fontColor(SemanticColors.textSecondary)
      Row({ space: SpacingTokens.xs }) {
        Button(this.firstSideLabel(), { type: ButtonType.Normal })
          .layoutWeight(1).height(34).borderRadius(RadiusTokens.sm)
          .fontSize(FontTokens.sizeCaption).fontWeight(FontWeight.Medium)
          .fontColor(!this.playAsBlack ? SemanticColors.textOnPrimary : SemanticColors.textPrimary)
          .backgroundColor(!this.playAsBlack ? SemanticColors.primary : SemanticColors.surfaceHover)
          .id('chess-side-first')
          .onClick(() => { this.onToggleSide(false); })
        Button($r('app.string.chess_side_second_black'), { type: ButtonType.Normal })
          .layoutWeight(1).height(34).borderRadius(RadiusTokens.sm)
          .fontSize(FontTokens.sizeCaption).fontWeight(FontWeight.Medium)
          .fontColor(this.playAsBlack ? SemanticColors.textOnPrimary : SemanticColors.textPrimary)
          .backgroundColor(this.playAsBlack ? SemanticColors.primary : SemanticColors.surfaceHover)
          .id('chess-side-second')
          .onClick(() => { this.onToggleSide(true); })
      }.width('100%')
      Text(this.thinking ? $r('app.string.computer_thinking', this.player) : $r('app.string.computer_your_turn'))
        .fontFamily(FontTokens.family).fontSize(FontTokens.sizeBody).fontWeight(FontTokens.weightMedium)
        .fontColor(SemanticColors.primary).id('computer-turn-status')
    }.width('100%').alignItems(HorizontalAlign.Start).padding(SpacingTokens.md)
      .backgroundColor(SemanticColors.surface).borderRadius(RadiusTokens.base).id('computer-opponent-panel')
  }
}
