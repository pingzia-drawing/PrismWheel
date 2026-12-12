# PrismWheel macOS 26/27 Liquid Glass 渲染铁律（防坑指南）

> 本文档记录实战中已踩过并根治的 macOS 26/27 原生 Liquid Glass 渲染陷阱，任何后续开发者或 Coding AI 修改 UI 时**必须严格遵守**。

## 铁律 1：禁止把非玻璃前景内容作为同级兄弟放进 `GlassEffectContainer`
- **现象**：把空玻璃底板（带 `.glassEffect()`）与图标、文字、分隔线作为同级兄弟放进同一个 `GlassEffectContainer` 时，AppKit/SwiftUI 底层 `NSGlassEffectContainerView` 会强制抬升玻璃节点的 Z-Order，导致**整层毛玻璃直接盖住下面的图标与文字**（只能看到模糊重影）。
- **强制规范**：采用 **两层物理分离架构**：
  - **Layer 0（纯玻璃底板层）**：`GlassEffectContainer { ... }.allowsHitTesting(false).zIndex(0)`，内部**只放**纯玻璃形状。
  - **Layer 1（前景内容层）**：放在 `GlassEffectContainer` **外部上方**的独立 `ZStack { ... }.zIndex(1)`，承载高亮扇块、发丝分隔线、App 图标、SF Symbols、文字标签和可点击热区。

## 铁律 2：传给 `.glassEffect(in:)` 的 `Shape` 必须是单闭合简单路径
- **现象**：使用内外双圆子路径试图挖空中心洞的复合路径（如 `AnnularRingShape`）传给 `.glassEffect(in:)` 时，系统玻璃合成器会忽略内洞并按外轮廓填充为实心圆盘。
- **强制规范**：`.glassEffect(in:)` 仅允许传入**单闭合简单路径**（例如 `Circle()`、`Capsule()`、单路径弯月扇环 `ConcentricArcBandShape`）。主环底板使用单路径 `Circle()`，中心 App 图标 Hub 放置在 Layer 1 上层通过独立材质与描边清晰区隔。

## 铁律 3：视觉管线大改后的验收红线
- 单元测试（`swift test`）只验证纯逻辑几何与状态机，**无法捕获 GPU 合成层遮挡或 Shape 挖洞失效**。
- 凡改动 `.glassEffect` / `GlassEffectContainer` / 自定义 `Shape` 结构时，必须在真实 macOS 26/27 窗口上确认「图标清晰锐利、文字可读、浅色/深色背景对比度正常、点击事件未被玻璃层拦截」后才算交付完成。
