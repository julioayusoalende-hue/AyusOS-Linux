#include <QApplication>
#include <QIcon>
#include <QImage>
#include <QStringList>
#include <QDir>
#include <QDebug>
#include <QRect>
#include <algorithm>
#include <cmath>

static QRect solidBounds(const QImage &im){
  QRect bounds;
  for(int y=0;y<im.height();++y) for(int x=0;x<im.width();++x)
    if(qAlpha(im.pixel(x,y))>=128) bounds=bounds.united(QRect(x,y,1,1));
  return bounds;
}

int main(int argc,char **argv){
  QApplication app(argc,argv);
  if(argc!=3) return 1;
  QString root=QString::fromLocal8Bit(argv[1]);
  QIcon::setThemeSearchPaths({root,"/usr/share/icons"});
  const QStringList variants={"AyusOS-Icons","AyusOS-Icons-Light"};
  const QList<QPair<QString,QString>> owned={
    {"folder","scalable/places/folder.svg"},
    {"inode-directory","scalable/places/inode-directory.svg"},
    {"user-home","scalable/places/user-home.svg"},
    {"org.kde.dolphin","scalable/apps/org.kde.dolphin.svg"},
    {"firefox","scalable/apps/firefox.svg"},
    {"thunderbird","scalable/apps/thunderbird.svg"},
    {"org.gimp.GIMP","scalable/apps/org.gimp.GIMP.svg"},
    {"org.kde.ktorrent","scalable/apps/org.kde.ktorrent.svg"},
    {"org.gnome.DiskUtility","scalable/apps/org.gnome.DiskUtility.svg"},
    {"btop","scalable/apps/btop.svg"},
    {"htop","scalable/apps/htop.svg"},
    {"libreoffice-writer","scalable/apps/libreoffice-writer.svg"},
    {"com.mitchellh.ghostty","scalable/apps/com.mitchellh.ghostty.svg"},
    {"org.kde.spectacle","scalable/apps/org.kde.spectacle.svg"},
    {"ayusos-software","scalable/apps/ayusos-software.svg"},
    {"cachyos-pi","scalable/apps/cachyos-pi.svg"}
  };
  for(const QString &theme:variants){
    QIcon::setThemeName(theme);
    for(const auto &pair:owned){
      for(int size:{16,32,64,128}){
        QImage actual=QIcon::fromTheme(pair.first).pixmap(size,size).toImage();
        QImage direct=QIcon(root+"/"+theme+"/"+pair.second).pixmap(size,size).toImage();
        if(actual.isNull()||actual!=direct){qCritical()<<theme<<pair.first<<size;return 2;}
      }
    }
    // Real rasterized optical footprint, compared with our native panel references.
    // Test canonical SVGs at common panel sizes; aliases are checked above.
    for(const QString &context:QStringList{"apps","devices"}){
      QDir dir(root+"/"+theme+"/scalable/"+context);
      for(const QString &file:dir.entryList({"*.svg"}, QDir::Files|QDir::NoSymLinks)){
        for(int size:{16,24,32,48,64,96,128}){
          QRect actual=solidBounds(QIcon(dir.filePath(file)).pixmap(size,size).toImage());
          QRect launcher=solidBounds(QIcon(root+"/"+theme+"/128x128/apps/start-here-kde-plasma.png").pixmap(size,size).toImage());
          QRect control=solidBounds(QIcon(QString::fromLocal8Bit(argv[2])).pixmap(size,size).toImage());
          if(actual.isEmpty()||launcher.isEmpty()||control.isEmpty()) return 4;
          int lo=std::min(launcher.width(),control.width())-1;
          int hi=std::max(launcher.width(),control.width())+1;
          if(actual.width()<lo||actual.width()>hi||actual.height()<lo||actual.height()>hi||
             std::abs(actual.left()+actual.right()-(size-1))>2||
             std::abs(actual.top()+actual.bottom()-(size-1))>2){
            qCritical()<<"Optical size mismatch"<<theme<<file<<size<<actual<<launcher<<control;return 5;
          }
        }
      }
    }
    qInfo()<<theme<<"OPTICAL_PANEL_SCALE_PASS";
    // Never let generic preference aliases shadow the distinct inherited
    // KDE System Settings/KCM icons (Qt falls back through hyphen prefixes).
    const QString inherited=theme.endsWith("Light")?"Papirus":"Papirus-Dark";
    QList<QImage> resolvedCategories;
    for(const QString &name:QStringList{"preferences-desktop-mouse","preferences-desktop-keyboard","preferences-desktop-sound","preferences-desktop-display","preferences-desktop-accessibility","preferences-desktop-wallpaper","preferences-desktop-color","preferences-desktop-font","preferences-system-network","preferences-system-notifications"}){
      QIcon::setThemeName(inherited);
      QImage expected=QIcon::fromTheme(name).pixmap(32,32).toImage();
      QIcon::setThemeName(theme);
      QImage actual=QIcon::fromTheme(name).pixmap(32,32).toImage();
      if(actual.isNull()){qCritical()<<"Missing KCM icon"<<name;return 6;}
      if(!expected.isNull() && actual!=expected){qCritical()<<"Incorrect category fallback"<<theme<<name;return 7;}
      if(!resolvedCategories.contains(actual)) resolvedCategories.push_back(actual);
    }
    if(resolvedCategories.size()<6){qCritical()<<"Categories insufficiently distinct"<<theme;return 8;}
    qInfo()<<theme<<"KCM_CATEGORY_FALLBACK_PASS"<<resolvedCategories.size();
    for(const QString &name:QStringList{"document-save","edit-copy","dialog-warning","audio-volume-high","network-wireless","dialog-error"}){
      if(QIcon::fromTheme(name).pixmap(32,32).isNull()){qCritical()<<"fallback missing"<<theme<<name;return 3;}
    }
    qInfo()<<theme<<"QT_ICON_RESOLUTION_PASS";
  }
  return 0;
}
