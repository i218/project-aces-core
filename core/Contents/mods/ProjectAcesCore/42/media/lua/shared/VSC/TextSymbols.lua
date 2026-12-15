-- Keep this source ASCII. B42 LexState.save truncates Reader characters to bytes,
-- then newstring decodes those bytes as UTF-8. Decimal UTF-8 escapes survive both.
VSC=VSC or {}
VSC.TextSymbols={degree="\194\176",missing="\226\128\148",ellipsis="\226\128\166"}
return VSC.TextSymbols
