// REQ: REQ-27-002
package org.meanders.settings.api;

import java.time.DayOfWeek;
import java.time.LocalTime;
import java.time.format.DateTimeFormatter;
import java.time.format.DateTimeParseException;
import java.util.Objects;

/** Weekend wall time ordered from Saturday 00:00 through Monday (Part 27). */
public record WeekendTime(DayOfWeek day, LocalTime time)
        implements Comparable<WeekendTime> {

    private static final DateTimeFormatter HH_MM =
            DateTimeFormatter.ofPattern("HH:mm");
    private static final String[] DAY_NAMES = {
            "Saturday", "Sunday", "Monday"
    };

    public WeekendTime {
        Objects.requireNonNull(day, "day");
        Objects.requireNonNull(time, "time");
        dayOffset(day);
        if (time.getSecond() != 0 || time.getNano() != 0) {
            throw new IllegalArgumentException(
                    "weekend time must have minute precision");
        }
    }

    /** Parses strings such as {@code "Saturday 22:00"}. */
    public static WeekendTime parse(String raw) {
        String trimmed = Objects.requireNonNull(raw, "raw").trim();
        int spaceIdx = trimmed.indexOf(' ');
        if (spaceIdx == -1) {
            throw new IllegalArgumentException(
                    "invalid weekend time: " + trimmed);
        }
        String dayPart = trimmed.substring(0, spaceIdx);
        String timePart = trimmed.substring(spaceIdx + 1).trim();
        DayOfWeek parsedDay = switch (asciiLower(dayPart)) {
            case "saturday" -> DayOfWeek.SATURDAY;
            case "sunday" -> DayOfWeek.SUNDAY;
            case "monday" -> DayOfWeek.MONDAY;
            default -> throw new IllegalArgumentException(
                    "invalid weekend day: " + dayPart);
        };
        try {
            LocalTime parsedTime = LocalTime.parse(timePart, HH_MM);
            return new WeekendTime(parsedDay, parsedTime);
        } catch (DateTimeParseException ex) {
            throw new IllegalArgumentException(
                    "invalid weekend clock: " + timePart, ex);
        }
    }

    public int minutesFromSaturdayMidnight() {
        return dayOffset(day) * 1440
                + time.getHour() * 60
                + time.getMinute();
    }

    public String format() {
        return DAY_NAMES[dayOffset(day)] + " " + HH_MM.format(time);
    }

    @Override
    public int compareTo(WeekendTime other) {
        return Integer.compare(
                minutesFromSaturdayMidnight(),
                other.minutesFromSaturdayMidnight());
    }

    private static String asciiLower(String s) {
        StringBuilder sb = new StringBuilder(s.length());
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            sb.append(c >= 'A' && c <= 'Z' ? (char) (c + 32) : c);
        }
        return sb.toString();
    }

    private static int dayOffset(DayOfWeek d) {
        return switch (d) {
            case SATURDAY -> 0;
            case SUNDAY -> 1;
            case MONDAY -> 2;
            default -> throw new IllegalArgumentException(
                    "weekend day must be Saturday, Sunday, or Monday");
        };
    }
}
