import SwiftUI

enum Palette {
  static func color(_ light: Int, _ dark: Int) -> Color {
    Color(
      uiColor: UIColor { traits in
        let rgb = traits.userInterfaceStyle == .dark ? dark : light
        return UIColor(
          red: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
          blue: CGFloat(rgb & 255) / 255, alpha: 1)
      })
  }
  static let accent = color(0x5040CF, 0xB4A6FF)
  static let canvas = color(0xF4F5FC, 0x10111B)
  static let income = color(0x007557, 0x54E1B0)
  static let expense = color(0xBC374F, 0xFF91A3)
  static let amber = color(0x985005, 0xFFC26D)
  static let blue = color(0x1263BA, 0x70C3FF)
  static let purple = color(0x8837BD, 0xD194FF)
  static let pink = color(0xB42775, 0xFF94CA)
  static let aqua = color(0x00748B, 0x59DEED)
}

struct Badge {
  let symbol: String
  let ink: Color
  let fill: Color
  init(_ symbol: String, _ ink: Color, _ fill: Color? = nil) {
    self.symbol = symbol
    self.ink = ink
    self.fill = fill ?? ink
  }
  static func category(_ name: String) -> Badge {
    let custom = [
      Palette.blue, Palette.pink, Palette.income, Palette.amber, Palette.purple, Palette.aqua,
    ]
    return switch name {
    case "Food & dining": Badge("fork.knife", Palette.amber, .orange)
    case "Shopping": Badge("bag.fill", Palette.blue, .cyan)
    case "Transport": Badge("car.fill", Palette.accent, .indigo)
    case "Entertainment": Badge("film.fill", Palette.pink, .pink)
    case "Bills & utilities": Badge("bolt.fill", Palette.expense, .red)
    case "Housing": Badge("house.fill", Palette.purple, .purple)
    case "Groceries": Badge("cart.fill", Palette.income, .green)
    case "Health": Badge("heart.fill", Palette.expense, .pink)
    case "Travel": Badge("airplane", Palette.aqua, .teal)
    case "Education": Badge("graduationcap.fill", Palette.blue, .blue)
    case "Salary": Badge("briefcase.fill", Palette.income, .mint)
    case "Freelance": Badge("laptopcomputer", Palette.accent)
    case "Investments": Badge("chart.line.uptrend.xyaxis", Palette.income)
    case "Refunds": Badge("arrow.uturn.backward", Palette.blue)
    case "Transfer": Badge("arrow.left.arrow.right", Palette.aqua)
    default:
      // A custom category keeps its color across launches and changes in spending rank.
      Badge("tag.fill", custom[name.utf8.reduce(0) { ($0 * 31 + Int($1)) % custom.count }])
    }
  }
  static func account(_ kind: String) -> Badge {
    switch kind {
    case "Bank": Badge("building.columns.fill", Palette.blue)
    case "Cash": Badge("banknote.fill", Palette.income)
    case "Credit card": Badge("creditcard.fill", Palette.amber, .orange)
    case "Investment": Badge("chart.line.uptrend.xyaxis", Palette.purple)
    default: Badge("wallet.bifold.fill", Palette.accent)
    }
  }
  func icon(_ size: CGFloat = 40) -> some View {
    Image(systemName: symbol).font(.system(size: size * 0.44, weight: .semibold))
      .foregroundStyle(ink).frame(width: size, height: size)
      .background(fill.opacity(0.15), in: RoundedRectangle(cornerRadius: size * 0.33))
      .accessibilityHidden(true)
  }
}

struct BalanceArt: View {
  var body: some View {
    LinearGradient(
      colors: [
        Color(red: 0.19, green: 0.18, blue: 0.65), Color(red: 0.36, green: 0.27, blue: 0.85),
        Color(red: 0.53, green: 0.35, blue: 0.98),
      ], startPoint: .leading, endPoint: .bottomTrailing
    )
    .overlay(alignment: .trailing) {
      GeometryReader { proxy in
        ForEach(0..<9, id: \.self) { i in
          Ellipse().stroke(.white.opacity(0.16), lineWidth: 1.2)
            .frame(width: CGFloat(112 + i * 14), height: CGFloat(166 + i * 14))
            .rotationEffect(.degrees(32))
            .position(x: proxy.size.width - 4, y: proxy.size.height + 16)
        }
      }
    }.clipped().accessibilityHidden(true)
  }
}

struct CashTile: View {
  @EnvironmentObject var s: Store
  let kind: Kind
  var body: some View {
    let income = kind == .income
    let color = income ? Palette.income : Palette.expense
    let value = s.db.total(kind, in: s.key)
    let last = s.db.total(kind, in: s.month.shift(-1).key)
    Button {
      s.activity(Filters(type: kind.rawValue))
    } label: {
      VStack(alignment: .leading, spacing: 7) {
        HStack(spacing: 6) {
          Image(systemName: income ? "arrow.down.left.circle.fill" : "arrow.up.right.circle.fill")
          Text(income ? "Income" : "Expenses").font(.subheadline.bold())
        }.foregroundStyle(color)
        Text(s.money(value)).font(.system(.title3, design: .rounded, weight: .bold)).lineLimit(1)
          .minimumScaleFactor(0.55)
        if last != 0 {
          Text(
            ((Double(value - last) / Double(last)).formatted(
              .percent.precision(.fractionLength(1)).sign(strategy: .always()))) + " vs last month"
          ).font(.caption2).foregroundStyle(color)
        }
      }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(14)
        .background(
          income ? Palette.color(0xD9F6EC, 0x10372F) : Palette.color(0xFFE4E8, 0x42212F),
          in: RoundedRectangle(cornerRadius: 20))
    }.buttonStyle(.plain)
  }
}
