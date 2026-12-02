// RAYON ADMIN — Small square launcher widget for Scriptable
// Add this script as a Small widget. Tap it to open the full Rayon Admin panel.

const widget = new ListWidget();

const gradient = new LinearGradient();
gradient.colors = [new Color("#102342"), new Color("#091326")];
gradient.locations = [0, 1];
widget.backgroundGradient = gradient;
widget.setPadding(12, 12, 12, 12);
widget.url = "scriptable:///run?scriptName=Rayon%20Admin";

// Subtle top accent
const top = widget.addStack();
top.centerAlignContent();
const dot = top.addText("●");
dot.font = Font.systemFont(7);
dot.textColor = new Color("#65D9A5");
top.addSpacer(4);
const topLabel = top.addText("RAYON");
topLabel.font = Font.boldSystemFont(8);
topLabel.textColor = new Color("#8FA9CE");
top.addSpacer();

widget.addSpacer();

const center = widget.addStack();
center.layoutVertically();
center.centerAlignContent();

const logo = center.addStack();
logo.size = new Size(58, 58);
logo.backgroundColor = new Color("#1C4E91");
logo.cornerRadius = 18;
logo.centerAlignContent();
logo.addSpacer();
const letter = logo.addText("R");
letter.font = Font.boldSystemFont(38);
letter.textColor = new Color("#FFFFFF");
logo.addSpacer();

center.addSpacer(9);

const caption = center.addText("Админ панель");
caption.font = Font.semiboldSystemFont(11);
caption.textColor = new Color("#E8F0FF");
caption.centerAlignText();
caption.minimumScaleFactor = 0.8;
caption.lineLimit = 1;

widget.addSpacer();

const bottom = widget.addStack();
bottom.centerAlignContent();
const hint = bottom.addText("ОТКРЫТЬ");
hint.font = Font.boldSystemFont(7);
hint.textColor = new Color("#648BC5");
bottom.addSpacer();
const arrow = bottom.addText("↗");
arrow.font = Font.boldSystemFont(9);
arrow.textColor = new Color("#648BC5");

widget.refreshAfterDate = new Date(Date.now() + 60 * 60 * 1000);

if (config.runsInWidget) {
  Script.setWidget(widget);
} else {
  await widget.presentSmall();
}
Script.complete();
