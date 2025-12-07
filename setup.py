#!/usr/bin/env python

from setuptools import setup, find_packages

setup(
    name="chm2pdf",
    version="0.9.3",
    description="A script to convert CHM files into PDF with large file support and PDF splitting",
    author="Massimo Sandal, Chris Karakas",
    author_email="devicerandom@gmail.com, chris@karakas-online.de",
    url="http://code.google.com/p/chm2pdf/",
    packages=find_packages(),
    scripts=["chm2pdf_optimized.py"],
    install_requires=[
        'beautifulsoup4>=4.9.0',
        'psutil>=5.8.0',
        'PyPDF2>=3.0.0',
    ],
    python_requires='>=3.6',
    classifiers=[
        "Development Status :: 4 - Beta",
        "Environment :: Console",
        "Intended Audience :: End Users/Desktop",
        "License :: OSI Approved :: GNU General Public License v2 (GPLv2)",
        "Operating System :: OS Independent",
        "Programming Language :: Python :: 3",
        "Topic :: Text Processing :: Markup :: HTML",
        "Topic :: Multimedia :: Graphics :: Graphics Conversion",
    ],
    long_description="""A script to convert CHM files into PDF. 
    This optimized version supports large CHM files (>20MB) and includes 
    automatic PDF splitting when the output exceeds 10 pages.
    Requires chmlib, pychm, htmldoc."""
)