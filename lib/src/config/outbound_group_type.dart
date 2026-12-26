/// How a connection with several profiles picks one of them.
enum OutboundGroupType {
  /// The fastest one, tested regularly.
  urlTest,

  /// The one chosen with `V2rayBox.selectOutbound`. sing-box only.
  selector,

  /// Spread connections over all of them. Xray only.
  loadBalance,
}
