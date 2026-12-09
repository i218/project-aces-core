import java.lang.instrument.Instrumentation;
import java.lang.reflect.Method;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.jar.JarFile;
import me.zed_0xff.zombie_buddy.Patch;
import net.bytebuddy.asm.Advice;
import net.bytebuddy.description.method.MethodDescription;

/** Use the installed Zombie Buddy translator and argument matcher. */
public final class NativePatchSignatureCheck {
    private static Instrumentation instrumentation;
    private static final List<String> OPTIONAL = List.of("viewpoint.", "sourcemove.", "vptw.", "local.pzvr.");

    public static void premain(String args, Instrumentation agent) {
        instrumentation = agent;
    }

    public static void main(String[] args) throws Exception {
        Method convert = Class.forName("me.zed_0xff.zombie_buddy.PatchTransformer")
            .getDeclaredMethod("transformPatchClass", Class.class, Instrumentation.class, int.class, boolean.class);
        convert.setAccessible(true);
        Class<?> matcherType = Class.forName("me.zed_0xff.zombie_buddy.PatchEngine$2");
        var constructor = matcherType.getDeclaredConstructors()[0];
        constructor.setAccessible(true);
        Method matches = matcherType.getDeclaredMethod("matches", MethodDescription.class);
        matches.setAccessible(true);
        List<String> required = List.of(args).subList(1, args.length);
        List<String> failures = new ArrayList<>();
        Set<String> skipped = new LinkedHashSet<>();
        int verified = 0;

        try (var jar = new JarFile(args[0])) {
            for (var entry : jar.stream().filter(e -> e.getName().startsWith("vsc/render/Patch")
                    && e.getName().endsWith(".class") && !e.getName().contains("$")).toList()) {
                String name = entry.getName().replace('/', '.').replaceFirst("\\.class$", "");
                var loader = NativePatchSignatureCheck.class.getClassLoader();
                Class<?> patch = Class.forName(name, false, loader);
                Patch info = patch.getAnnotation(Patch.class);
                if (info == null) continue;
                Class<?> target;
                try {
                    target = Class.forName(info.className(), false, loader);
                } catch (ClassNotFoundException e) {
                    if (OPTIONAL.stream().anyMatch(info.className()::startsWith)
                        && required.stream().noneMatch(info.className()::startsWith)) skipped.add(info.className());
                    else failures.add(name + ": missing target " + info.className());
                    continue;
                }
                Class<?> advice = (Class<?>) convert.invoke(null, patch, instrumentation, 0, false);
                Arguments expected = arguments(advice);
                Object matcher = constructor.newInstance(expected.types.isEmpty() && !expected.all,
                    info.strictMatch(), expected.types, expected.exact, 0);
                boolean found = false;
                for (Method method : target.getDeclaredMethods()) {
                    if (method.getName().equals(info.methodName())
                        && (expected.all || (Boolean) matches.invoke(matcher, new MethodDescription.ForLoadedMethod(method)))) {
                        found = true;
                        break;
                    }
                }
                if (found) verified++;
                else failures.add(name + " -> " + info.className() + "." + info.methodName() + expected.types);
            }
        }
        skipped.forEach(target -> System.out.println("OPTIONAL ABSENT " + target));
        if (!failures.isEmpty()) throw new AssertionError(String.join("\n", failures));
        if (verified == 0) throw new AssertionError("No patch declarations checked");
        System.out.println("PASS installed Zombie Buddy matcher: " + verified + " declarations");
    }

    private record Arguments(List<Map<Integer,Class<?>>> types, List<Boolean> exact, boolean all) {}

    private static Arguments arguments(Class<?> advice) {
        List<Map<Integer,Class<?>>> types = new ArrayList<>();
        List<Boolean> exact = new ArrayList<>();
        boolean all = false;
        for (Method method : advice.getDeclaredMethods()) {
            if (!method.isAnnotationPresent(Advice.OnMethodEnter.class)
                && !method.isAnnotationPresent(Advice.OnMethodExit.class)) continue;
            Map<Integer,Class<?>> mapped = new HashMap<>();
            boolean indexed = false;
            var parameters = method.getParameters();
            for (int i = 0; i < parameters.length; i++) {
                var parameter = parameters[i];
                var argument = parameter.getAnnotation(Advice.Argument.class);
                if (argument != null) {
                    Class<?> type = parameter.getType();
                    mapped.put(argument.value(), type.isArray() ? type.getComponentType() : type);
                    indexed = true;
                } else if (parameter.isAnnotationPresent(Advice.AllArguments.class)) all = true;
                else if (!parameter.isAnnotationPresent(Advice.This.class)
                    && !parameter.isAnnotationPresent(Advice.Return.class)
                    && !parameter.isAnnotationPresent(Advice.Local.class)
                    && !parameter.isAnnotationPresent(Advice.Thrown.class)) mapped.put(i, parameter.getType());
            }
            if (!mapped.isEmpty()) {
                types.add(mapped);
                exact.add(!indexed);
            }
        }
        return new Arguments(types, exact, all);
    }
}
